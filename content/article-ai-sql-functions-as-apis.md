# Snowflake AI SQL Functions: Why They Exist, and How to Expose Them as APIs

*14 functions that eliminate your entire ML inference pipeline. Then we turn them into REST APIs.*

**Reading Time:** 12 minutes
**Difficulty:** Intermediate
**Prerequisites:** Snowflake account, basic SQL, API concepts
**Coffee Required:** A full pot. We're replacing infrastructure, not configuring it.

---

> **What we're building:** A complete understanding of why Snowflake created AI SQL functions, the development speed they unlock, and three production patterns to expose them as REST APIs for third-party consumption.

---

## The World Before AI SQL Functions

Let me describe a pipeline I reviewed last year for a fintech in Riyadh.

They wanted to classify customer support tickets. The architecture:

1. Snowflake table with tickets (source of truth)
2. Python service on EC2 polling for new rows every 5 minutes
3. OpenAI API calls with retry logic, rate limiting, backoff
4. Results written back to Snowflake via Snowpark
5. A separate monitoring service tracking token costs
6. IAM roles, VPC peering, secrets rotation for API keys
7. A dedicated team managing the Python environment

Seven layers of infrastructure. Four services. Three cloud billing consoles. Two engineers maintaining it full-time.

The replacement:

```sql
SELECT 
    ticket_id,
    AI_CLASSIFY(ticket_text, ['billing', 'technical', 'general', 'fraud']) AS category
FROM support_tickets
WHERE created_at > DATEADD(hour, -1, CURRENT_TIMESTAMP());
```

One line. Same result. No infrastructure.

That's not a marginal improvement. That's a category elimination.

---

## Why Snowflake Created Them

The strategic insight is simple: **data gravity wins.**

Every organization already has their data in a warehouse. The traditional AI workflow forces that data OUT of the warehouse, through external models, and back IN. This creates:

- **Security exposure** (data leaves the trust boundary)
- **Cost multiplication** (egress + compute + ingress + API fees)
- **Governance gaps** (RBAC doesn't follow data to OpenAI)
- **Latency** (network hops, serialization, queue management)
- **Operational burden** (rate limits, retries, versioning, deprecation)

Snowflake's bet: bring the models TO the data, not data to the models.

The result is 14 functions that cover 90% of what teams build custom ML inference pipelines for:

| Function | What It Replaces |
|----------|------------------|
| AI_COMPLETE | OpenAI/Anthropic SDK + prompt management |
| AI_CLASSIFY | scikit-learn classifiers + training pipelines |
| AI_FILTER | Custom NLP filtering logic |
| AI_EXTRACT | RegEx + NER libraries + document parsers |
| AI_SENTIMENT | VADER/TextBlob + manual calibration |
| AI_REDACT | Presidio/spaCy PII detection + masking |
| AI_PARSE_DOCUMENT | Tesseract OCR + layout parsing |
| AI_TRANSCRIBE | Whisper + diarization pipeline |
| AI_TRANSLATE | Google Translate API + batch management |
| AI_EMBED | Sentence-transformers + vector DB |
| AI_SIMILARITY | Cosine similarity + embedding generation |
| AI_AGG | MapReduce summarization + chunking |
| AI_SUMMARIZE_AGG | BART/T5 summarization models |
| SUMMARIZE | Same as above, per-row variant |

---

## The Development Speed Multiplier

Let me quantify the difference with a real scenario.

**Task:** Process 10,000 customer feedback entries. For each: detect language, translate to English, classify sentiment, extract key topics, redact PII, store results.

### Traditional Approach (Python + External APIs)

```
Development time: 2-3 weeks
Infrastructure:
  - Python service (EC2/Cloud Run)
  - OpenAI API key management
  - Rate limiting logic (3,500 RPM on GPT-4)
  - Retry/backoff for 429 errors
  - Batch processing for cost optimization
  - Secret management (Vault/AWS Secrets Manager)
  - Monitoring (Datadog/CloudWatch)
  - CI/CD for the Python service
  
Maintenance: Ongoing (model deprecation, SDK updates, billing reconciliation)
```

### AI SQL Functions Approach

```sql
SELECT 
    feedback_id,
    AI_TRANSLATE(feedback_text, '', 'en') AS english_text,
    AI_SENTIMENT(AI_TRANSLATE(feedback_text, '', 'en'), ['service', 'quality', 'price']) AS sentiment,
    AI_CLASSIFY(AI_TRANSLATE(feedback_text, '', 'en'), 
        ['billing', 'product', 'service', 'technical']) AS category,
    AI_REDACT(feedback_text) AS safe_text
FROM customer_feedback
WHERE created_at > DATEADD(day, -1, CURRENT_TIMESTAMP());
```

```
Development time: 30 minutes
Infrastructure: None (Snowflake manages everything)
Maintenance: None (Snowflake manages model lifecycle)
```

The speed multiplier isn't 2x or 5x. It's 50-100x for the initial build, and the maintenance cost drops to zero.

---

## The 14 Functions, Grouped by Purpose

### Text Intelligence (5 functions)

| Function | Syntax | Returns | Use Case |
|----------|--------|---------|----------|
| `AI_COMPLETE` | `AI_COMPLETE(model, prompt, options)` | VARCHAR/OBJECT | Open-ended generation, custom analysis |
| `AI_CLASSIFY` | `AI_CLASSIFY(text, ['label1','label2'])` | OBJECT | Route tickets, tag content, categorize |
| `AI_FILTER` | `AI_FILTER(PROMPT('condition: {0}', col))` | BOOLEAN | WHERE-clause filtering with reasoning |
| `AI_SENTIMENT` | `AI_SENTIMENT(text, ['aspect1','aspect2'])` | OBJECT | Aspect-based sentiment (-1 to 1) |
| `AI_REDACT` | `AI_REDACT(text)` | VARCHAR | PII masking for compliance |

### Document Intelligence (3 functions)

| Function | Syntax | Returns | Use Case |
|----------|--------|---------|----------|
| `AI_EXTRACT` | `AI_EXTRACT(file, responseFormat)` | OBJECT | Pull specific fields from PDFs/images |
| `AI_PARSE_DOCUMENT` | `AI_PARSE_DOCUMENT(file, options)` | OBJECT | Full text + layout extraction (OCR) |
| `AI_TRANSCRIBE` | `AI_TRANSCRIBE(audio_file, options)` | OBJECT | Audio/video to text with timestamps |

### Language & Embeddings (3 functions)

| Function | Syntax | Returns | Use Case |
|----------|--------|---------|----------|
| `AI_TRANSLATE` | `AI_TRANSLATE(text, 'en', 'ar')` | VARCHAR | 23 languages, auto-detect source |
| `AI_EMBED` | `AI_EMBED(model, text)` | VECTOR | Semantic search, clustering, RAG |
| `AI_SIMILARITY` | `AI_SIMILARITY(text1, text2)` | FLOAT | Fuzzy matching, deduplication |

### Aggregation & Summarization (3 functions)

| Function | Syntax | Returns | Use Case |
|----------|--------|---------|----------|
| `AI_AGG` | `AI_AGG(col, 'instruction')` | VARCHAR | Custom aggregation across rows |
| `AI_SUMMARIZE_AGG` | `AI_SUMMARIZE_AGG(col)` | VARCHAR | Auto-summarize grouped rows |
| `SUMMARIZE` | `SNOWFLAKE.CORTEX.SUMMARIZE(text)` | VARCHAR | Per-row text condensation |

---

## The Governance Advantage Nobody Talks About

Here's what doesn't appear in feature comparisons but matters enormously in regulated industries:

**When you call OpenAI from Python, your RBAC stops at the Python service boundary.**

When you use AI SQL functions:
- Row Access Policies still apply (user only sees rows they're authorized for)
- Masking Policies still apply (columns are masked before reaching the AI function)
- Data never leaves Snowflake's service perimeter
- Audit logs capture every AI call (CORTEX_FUNCTIONS_USAGE_HISTORY)
- Role-based access controls who can even call AI functions (SNOWFLAKE.CORTEX_USER)

For PDPL, GDPR, HIPAA: this is the difference between "we have a policy" and "the infrastructure enforces it."

### The RBAC Model for AI Services

The companion repository deploys a three-role hierarchy that separates concerns:

```
                    ACCOUNTADMIN
                         |
                    SYSADMIN
                         |
                 AI_SERVICES_ADMIN ←── deploys, monitors, manages
                    /          \
         AI_SERVICES_API    AI_SERVICES_CONSUMER ←── external callers
                |
        SNOWFLAKE.CORTEX_USER (required for AI function access)
```

| Role | Can Do | Cannot Do |
|------|--------|-----------|
| `AI_SERVICES_ADMIN` | Deploy services, alter objects, view audit logs | N/A (full control) |
| `AI_SERVICES_API` | Execute AI functions directly | DDL, drop objects |
| `AI_SERVICES_CONSUMER` | Call API procedures only | Direct AI function access, bypass validation |

The key design: **CONSUMER never touches AI functions directly.** They call procedures that validate input, execute AI functions as OWNER, log the call, and return a structured response. This gives you:

1. **Input validation** (reject empty/oversized input before spending tokens)
2. **Audit trail** (every call logged with user, role, IP, latency)
3. **Cost containment** (procedures control which models/functions are used)
4. **Future rate limiting** (add throttling in the procedure, not the caller)

The full setup is automated. One command:

```bash
./scripts/deploy.sh my-admin-connection
```

This creates the database, warehouse, roles, grants, procedures, monitoring views, and optionally deploys the SPCS container. Teardown is equally simple:

```bash
snow sql -f sql/99_teardown.sql -c my-admin-connection
```

---

## Exposing AI Functions as REST APIs

Now the practical question: your data team builds these AI-powered queries. Your mobile app, your partner's system, your customer portal needs to consume them. How?

Three production patterns, ordered by complexity.

---

### Pattern 1: Snowflake SQL API (Simplest)

The SQL API lets any HTTP client execute SQL remotely. Your AI functions are already SQL. Connect the dots.

**Architecture:**

```
Third-Party App → HTTPS POST → Snowflake SQL API → AI Function → JSON Response
```

**Implementation:**

```bash
curl -X POST \
  "https://YOUR_ACCOUNT.snowflakecomputing.com/api/v2/statements/" \
  -H "Authorization: Bearer $SNOWFLAKE_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "SELECT AI_CLASSIFY($1, ARRAY_CONSTRUCT($2, $3, $4)) AS category",
    "bindings": {
      "1": {"type": "TEXT", "value": "My order never arrived"},
      "2": {"type": "TEXT", "value": "shipping"},
      "3": {"type": "TEXT", "value": "billing"},
      "4": {"type": "TEXT", "value": "product"}
    },
    "warehouse": "API_WH",
    "database": "AI_SERVICES",
    "schema": "PUBLIC"
  }'
```

**Response:**

```json
{
  "resultSetMetaData": {"numRows": 1},
  "data": [["shipping"]]
}
```

**When to use:**
- Quick integration, low volume (< 100 req/min)
- Internal services that already have Snowflake credentials
- Prototyping before building dedicated services

**Authentication options:**
- OAuth 2.0 tokens
- Key-pair JWT
- Programmatic Access Tokens (PAT)

**Limitation:** Asynchronous by nature. High-frequency, sub-100ms latency requirements won't work here.

---

### Pattern 2: SPCS Service Functions (Production-Grade)

Snowpark Container Services (SPCS) lets you deploy containers that run INSIDE Snowflake's infrastructure. The container can expose HTTP endpoints and call AI functions with zero network hops.

**Architecture:**

```
Third-Party App → Public HTTPS Endpoint → SPCS Container (FastAPI) → AI Functions → Response
```

**Step 1: Build the API container**

```python
# app.py
from fastapi import FastAPI
from pydantic import BaseModel
from snowflake.snowpark import Session
import os

app = FastAPI(title="AI Services API")

def get_session():
    return Session.builder.configs({
        "account": os.getenv("SNOWFLAKE_ACCOUNT"),
        "host": os.getenv("SNOWFLAKE_HOST"),
        "authenticator": "oauth",
        "token": open("/snowflake/session/token").read(),
        "warehouse": "API_WH",
        "database": "AI_SERVICES",
        "schema": "PUBLIC"
    }).create()

class TextInput(BaseModel):
    text: str
    categories: list[str] = None

class AnalysisResponse(BaseModel):
    sentiment: dict
    category: str
    redacted: str
    summary: str

@app.post("/v1/analyze", response_model=AnalysisResponse)
async def analyze_text(payload: TextInput):
    session = get_session()
    
    cats = payload.categories or ['general', 'technical', 'billing']
    cats_sql = ", ".join([f"'{c}'" for c in cats])
    
    result = session.sql(f"""
        SELECT 
            AI_SENTIMENT($${payload.text}$$, ['quality','service']) AS sentiment,
            AI_CLASSIFY($${payload.text}$$, ARRAY_CONSTRUCT({cats_sql})):labels[0]::VARCHAR AS category,
            AI_REDACT($${payload.text}$$) AS redacted,
            SNOWFLAKE.CORTEX.SUMMARIZE($${payload.text}$$) AS summary
    """).collect()
    
    row = result[0]
    return AnalysisResponse(
        sentiment=row["SENTIMENT"],
        category=row["CATEGORY"],
        redacted=row["REDACTED"],
        summary=row["SUMMARY"]
    )

@app.post("/v1/classify")
async def classify_text(payload: TextInput):
    session = get_session()
    cats = payload.categories or ['positive', 'negative', 'neutral']
    cats_sql = ", ".join([f"'{c}'" for c in cats])
    
    result = session.sql(f"""
        SELECT AI_CLASSIFY($${payload.text}$$, 
            ARRAY_CONSTRUCT({cats_sql})):labels[0]::VARCHAR AS label
    """).collect()
    
    return {"label": result[0]["LABEL"]}

@app.post("/v1/embed")
async def embed_text(payload: TextInput):
    session = get_session()
    result = session.sql(f"""
        SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', $${payload.text}$$)::ARRAY AS vector
    """).collect()
    
    return {"vector": result[0]["VECTOR"]}
```

**Step 2: Dockerfile**

```dockerfile
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
EXPOSE 8080
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8080"]
```

**Step 3: Deploy to SPCS**

```sql
-- Create compute pool
CREATE COMPUTE POOL IF NOT EXISTS ai_api_pool
  MIN_NODES = 1 MAX_NODES = 3
  INSTANCE_FAMILY = CPU_X64_XS;

-- Create service with public endpoint
CREATE SERVICE ai_api_service
  IN COMPUTE POOL ai_api_pool
  FROM SPECIFICATION $$
spec:
  containers:
  - name: api
    image: /ai_services/public/repo/ai_api:latest
    env:
      SNOWFLAKE_ACCOUNT: YOUR_ACCOUNT
      SNOWFLAKE_HOST: YOUR_ACCOUNT.snowflakecomputing.com
    readinessProbe:
      port: 8080
      path: /docs
  endpoints:
  - name: api
    port: 8080
    public: true
  $$;
```

**Step 4: Create Service Function (optional, for SQL callers)**

```sql
CREATE FUNCTION classify_via_api(text VARCHAR)
  RETURNS VARCHAR
  SERVICE = ai_api_service
  ENDPOINT = api
  AS '/v1/classify';
```

**When to use:**
- Production APIs serving external applications
- Sub-second latency requirements
- Need custom business logic wrapping AI functions
- Want OpenAPI/Swagger auto-documentation

---

### Pattern 3: Snowflake UDF + External Access Integration (Hybrid)

For cases where you want a simple SQL function that's callable from the SQL API, but with the simplicity of a UDF:

```sql
-- Wrap AI functions in a stored procedure with clean interface
CREATE OR REPLACE PROCEDURE AI_SERVICES.PUBLIC.ANALYZE_TEXT(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT NULL
)
RETURNS OBJECT
LANGUAGE SQL
AS
$$
DECLARE
    result OBJECT;
BEGIN
    SELECT OBJECT_CONSTRUCT(
        'sentiment', AI_SENTIMENT(:p_text, ['quality', 'service', 'price']),
        'category', AI_CLASSIFY(:p_text, 
            COALESCE(:p_categories, ARRAY_CONSTRUCT('general','technical','billing'))
        ):labels[0]::VARCHAR,
        'redacted', AI_REDACT(:p_text),
        'summary', SNOWFLAKE.CORTEX.SUMMARIZE(:p_text)
    ) INTO :result;
    
    RETURN result;
END;
$$;
```

Then call via SQL API:

```bash
curl -X POST "$SNOWFLAKE_URL/api/v2/statements/" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"statement": "CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT(?)", 
       "bindings": {"1": {"type": "TEXT", "value": "The product broke after one day"}}}'
```

**When to use:**
- Medium complexity, don't need a full container
- Want to expose multiple AI functions as a single callable unit
- SQL API is sufficient for your latency needs

---

## Choosing Your Pattern

| Criteria | SQL API Direct | Stored Procedure + SQL API | SPCS FastAPI |
|----------|---------------|---------------------------|--------------|
| **Setup time** | 5 minutes | 30 minutes | 2-3 hours |
| **Latency** | 500ms-2s | 500ms-2s | 100-500ms |
| **Customization** | Low | Medium | High |
| **Auth options** | OAuth/JWT/PAT | Same | OAuth + custom |
| **Rate limiting** | Snowflake managed | Same | Custom (nginx, etc.) |
| **OpenAPI docs** | No | No | Yes (auto-generated) |
| **Best for** | Internal tools | Multi-function workflows | External-facing APIs |

---

## Cost Model

AI SQL functions bill on **credits per million tokens**.

| Function | Billing Basis |
|----------|--------------|
| AI_COMPLETE, AI_CLASSIFY, AI_FILTER | Input + output tokens |
| AI_EMBED, AI_SIMILARITY | Input tokens only |
| AI_PARSE_DOCUMENT | Per page processed |
| AI_EXTRACT | Pages (970 tokens each) + output |
| AI_TRANSCRIBE | 50 tokens/second of audio |
| SUMMARIZE, AI_TRANSLATE | Input + output tokens |

**Approximate costs (July 2026):**
- llama3.1-8b: ~0.03 credits per 1K tokens
- llama3.1-70b: ~0.10 credits per 1K tokens
- claude-sonnet-4-6: ~0.20 credits per 1K tokens

**Monitoring:**

```sql
SELECT 
    DATE_TRUNC('day', START_TIME) AS day,
    FUNCTION_NAME,
    MODEL_NAME,
    COUNT(*) AS calls,
    SUM(TOKENS_SENT + TOKENS_RECEIVED) AS total_tokens,
    SUM(TOKEN_CREDITS) AS credits_consumed
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1, 2, 3
ORDER BY credits_consumed DESC;
```

---

## The Bigger Picture

Here's what I think most teams miss:

AI SQL functions aren't just "AI in SQL." They're a fundamental shift in where intelligence lives in your stack.

Today: Intelligence is in application code (Python services calling LLMs).
Tomorrow: Intelligence is in the data layer (SQL functions called by anything).

This inverts the dependency. Your mobile app, your partner API, your internal dashboard, your Tableau report, your dbt model... they all call the SAME AI functions with the SAME governance, the SAME audit trail, the SAME cost tracking.

You don't build AI services anymore. You query them.

---

**Repository:** [github.com/mcharni76/ai-sql-functions](https://github.com/mcharni76/ai-sql-functions)

Deploy in 2 minutes:
```bash
git clone https://github.com/mcharni76/ai-sql-functions.git
cd ai-sql-functions
./scripts/deploy.sh your-connection
```

---

*About the Author: [Marawen Charni](https://www.linkedin.com/in/mcharni) is a Solutions Engineer at Snowflake, based in the Middle East. He believes the best AI architecture is the one with the fewest moving parts.*

*Follow on Medium: [@marawen.cherni](https://medium.com/@marawen.cherni)*

---

### A Note on How This Article Came to Be

> **Figures:** Generated with **Gemini** in infographic style.
> **Content:** Assisted by **Snowflake Cortex Code**.
> **Experience:** Based on production implementations across aviation, fintech, and government sectors in Saudi Arabia.
