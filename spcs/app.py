from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
from snowflake.snowpark import Session
from pathlib import Path
import os
import time
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("ai-api")

app = FastAPI(
    title="AI Services API",
    description="REST API exposing Snowflake Cortex AI SQL Functions",
    version="1.0.0",
)


def get_session() -> Session:
    token_path = Path("/snowflake/session/token")
    if token_path.exists():
        return Session.builder.configs({
            "account": os.getenv("SNOWFLAKE_ACCOUNT"),
            "host": os.getenv("SNOWFLAKE_HOST"),
            "authenticator": "oauth",
            "token": token_path.read_text().strip(),
            "warehouse": os.getenv("SNOWFLAKE_WAREHOUSE", "AI_SERVICES_WH"),
            "database": os.getenv("SNOWFLAKE_DATABASE", "AI_SERVICES"),
            "schema": os.getenv("SNOWFLAKE_SCHEMA", "PUBLIC"),
        }).create()
    else:
        return Session.builder.configs({
            "connection_name": os.getenv("SNOWFLAKE_CONNECTION_NAME", "default"),
        }).create()


class TextInput(BaseModel):
    text: str = Field(..., min_length=1, max_length=50000)
    categories: list[str] | None = None
    aspects: list[str] | None = None


class ClassifyInput(BaseModel):
    text: str = Field(..., min_length=1, max_length=50000)
    categories: list[str] = Field(default=["positive", "negative", "neutral"])


class TranslateInput(BaseModel):
    text: str = Field(..., min_length=1, max_length=50000)
    target_language: str = Field(default="en", max_length=5)
    source_language: str = Field(default="", max_length=5)


class SimilarityInput(BaseModel):
    text1: str = Field(..., min_length=1, max_length=10000)
    text2: str = Field(..., min_length=1, max_length=10000)


@app.get("/health")
def health():
    return {"status": "healthy", "service": "ai-services-api", "version": "1.0.0"}


@app.post("/v1/analyze")
def analyze_text(payload: TextInput):
    start = time.time()
    session = get_session()

    cats = payload.categories or ["general", "technical", "billing", "complaint"]
    aspects = payload.aspects or ["quality", "service", "price"]
    cats_sql = ", ".join([f"'{c}'" for c in cats])
    aspects_sql = ", ".join([f"'{a}'" for a in aspects])

    try:
        result = session.sql(f"""
            SELECT 
                AI_CLASSIFY($${payload.text}$$, ARRAY_CONSTRUCT({cats_sql})):labels[0]::VARCHAR AS category,
                AI_SENTIMENT($${payload.text}$$, ARRAY_CONSTRUCT({aspects_sql})) AS sentiment,
                AI_REDACT($${payload.text}$$) AS redacted,
                SNOWFLAKE.CORTEX.SUMMARIZE($${payload.text}$$) AS summary
        """).collect()
    except Exception as e:
        logger.error(f"AI function error: {e}")
        raise HTTPException(status_code=500, detail=str(e))

    row = result[0]
    latency_ms = int((time.time() - start) * 1000)

    return {
        "status": "SUCCESS",
        "category": row["CATEGORY"],
        "sentiment": row["SENTIMENT"],
        "redacted": row["REDACTED"],
        "summary": row["SUMMARY"],
        "latency_ms": latency_ms,
    }


@app.post("/v1/classify")
def classify_text(payload: ClassifyInput):
    session = get_session()
    cats_sql = ", ".join([f"'{c}'" for c in payload.categories])

    try:
        result = session.sql(f"""
            SELECT AI_CLASSIFY($${payload.text}$$, 
                ARRAY_CONSTRUCT({cats_sql})):labels[0]::VARCHAR AS label
        """).collect()
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

    return {"status": "SUCCESS", "label": result[0]["LABEL"]}


@app.post("/v1/redact")
def redact_text(payload: TextInput):
    session = get_session()

    try:
        result = session.sql(f"""
            SELECT AI_REDACT($${payload.text}$$) AS redacted
        """).collect()
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

    return {"status": "SUCCESS", "redacted": result[0]["REDACTED"]}


@app.post("/v1/translate")
def translate_text(payload: TranslateInput):
    session = get_session()

    try:
        result = session.sql(f"""
            SELECT AI_TRANSLATE($${payload.text}$$, '{payload.source_language}', '{payload.target_language}') AS translated
        """).collect()
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

    return {
        "status": "SUCCESS",
        "translated": result[0]["TRANSLATED"],
        "target_language": payload.target_language,
    }


@app.post("/v1/similarity")
def compare_texts(payload: SimilarityInput):
    session = get_session()

    try:
        result = session.sql(f"""
            SELECT AI_SIMILARITY($${payload.text1}$$, $${payload.text2}$$) AS score
        """).collect()
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

    return {"status": "SUCCESS", "similarity": float(result[0]["SCORE"])}


@app.post("/v1/embed")
def embed_text(payload: TextInput):
    session = get_session()

    try:
        result = session.sql(f"""
            SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', $${payload.text}$$)::ARRAY AS vector
        """).collect()
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

    return {"status": "SUCCESS", "vector": result[0]["VECTOR"]}
