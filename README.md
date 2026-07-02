# Snowflake AI SQL Functions Workshop

**From zero to production REST API in one afternoon.**

A hands-on workshop that teaches all 14 Snowflake Cortex AI SQL functions, demonstrates their value versus traditional approaches, and culminates in exposing them as APIs for third-party consumption.

## Workshop Flow

```
Lab 00: Setup          → RBAC + database + sample data (10 min)
Lab 01: Text           → AI_COMPLETE, AI_CLASSIFY, AI_FILTER, AI_SENTIMENT, AI_REDACT (30 min)
Lab 02: Documents      → AI_EXTRACT, AI_PARSE_DOCUMENT, AI_TRANSCRIBE, AI_TRANSLATE (25 min)
Lab 03: Search         → AI_EMBED, AI_SIMILARITY, SUMMARIZE, AI_AGG, AI_SUMMARIZE_AGG (25 min)
Lab 04: Value          → Convenience functions, pipelines, governance, cost tracking (25 min)
Lab 05: APIs           → Stored procedures + SQL API + RBAC boundary (25 min)
Lab 06: SPCS Capstone  → FastAPI container + REST endpoints + service functions (30 min)
                                                                          ─────────
                                                                    Total: ~2.5 hours
```

## Quick Start

```bash
git clone https://github.com/mcharni76/ai-sql-functions.git
cd ai-sql-functions

# Run setup (requires ACCOUNTADMIN)
snow sql -f sql/00_setup.sql -c your-connection

# Then run labs 01-06 in order in Snowsight or your SQL editor
```

## Prerequisites

| Requirement | Why |
|-------------|-----|
| Snowflake account | Any edition with Cortex AI access |
| [Snow CLI](https://docs.snowflake.com/en/developer-guide/snowflake-cli) | Run setup/teardown scripts |
| ACCOUNTADMIN role | Initial setup (roles, grants, cross-region) |
| Docker | Only for Lab 06 (SPCS deployment) |

## What You'll Build

By the end of this workshop, you will have:

1. **Mastered 14 AI functions** — text, documents, audio, embeddings, aggregation
2. **Production enrichment pipeline** — translate → classify → score → redact → store
3. **Governance layer** — safe views, audit logs, PII redaction, cost tracking
4. **REST API** — callable from any mobile app, partner system, or HTTP client
5. **RBAC security model** — consumers call procedures, never raw AI functions

## RBAC Model

```
         AI_LAB_ADMIN ←── You (workshop participant)
            /      \
  CORTEX_USER    AI_LAB_CONSUMER ←── API callers (procedures only)
```

| Role | Access |
|------|--------|
| `AI_LAB_ADMIN` | Full control: AI functions + DDL + monitoring |
| `AI_LAB_CONSUMER` | Procedures ONLY (no direct AI access, no tables) |

## Project Structure

```
ai-sql-functions/
├── sql/                           # RUN THESE IN ORDER
│   ├── 00_setup.sql               # RBAC + database + sample data
│   ├── 01_text_intelligence.sql   # AI_COMPLETE, CLASSIFY, FILTER, SENTIMENT, REDACT
│   ├── 02_document_intelligence.sql # AI_EXTRACT, PARSE_DOCUMENT, TRANSCRIBE, TRANSLATE
│   ├── 03_embeddings_search.sql   # AI_EMBED, SIMILARITY, SUMMARIZE, AGG, SUMMARIZE_AGG
│   ├── 04_value_patterns.sql      # Convenience funcs, pipelines, governance, cost
│   ├── 05_api_exposure.sql        # Stored procedures + SQL API + RBAC boundary
│   ├── 06_spcs_capstone.sql       # SPCS container deployment (final lab)
│   └── 99_teardown.sql            # Clean removal
├── spcs/                          # FastAPI container (for Lab 06)
│   ├── app.py                     # 6 REST endpoints
│   ├── Dockerfile
│   └── requirements.txt
├── data/                          # Sample data (bilingual support tickets)
│   └── support_tickets.csv
├── scripts/
│   └── deploy.sh                  # Automated setup + SPCS deployment
├── docs/                          # Reference wiki
│   ├── 01-deployment-guide.md
│   ├── 02-rbac-model.md
│   ├── 03-function-reference.md
│   ├── 04-api-reference.md
│   ├── 05-troubleshooting.md
│   └── 06-cost-monitoring.md
├── content/                       # Article + LinkedIn (supplementary)
│   ├── article-ai-sql-functions-as-apis.md
│   ├── diagram-prompts.md
│   └── linkedin-post.md
└── README.md
```

## The 14 Functions

| # | Function | Lab | What It Replaces |
|---|----------|-----|------------------|
| 1 | AI_COMPLETE | 01 | OpenAI/Anthropic SDK |
| 2 | AI_CLASSIFY | 01 | scikit-learn classifiers |
| 3 | AI_FILTER | 01 | Custom NLP filtering |
| 4 | AI_SENTIMENT | 01 | VADER/TextBlob |
| 5 | AI_REDACT | 01 | Presidio/spaCy PII |
| 6 | AI_EXTRACT | 02 | RegEx + NER libraries |
| 7 | AI_PARSE_DOCUMENT | 02 | Tesseract OCR |
| 8 | AI_TRANSCRIBE | 02 | Whisper pipeline |
| 9 | AI_TRANSLATE | 02 | Google Translate API |
| 10 | AI_EMBED | 03 | sentence-transformers |
| 11 | AI_SIMILARITY | 03 | Cosine similarity + FAISS |
| 12 | SUMMARIZE | 03 | BART/T5 models |
| 13 | AI_AGG | 03 | MapReduce summarization |
| 14 | AI_SUMMARIZE_AGG | 03 | Custom chunking pipelines |

## API Endpoints (After Lab 05+06)

### SQL API (Pattern 1 — any HTTP client)

```bash
curl -X POST "https://YOUR_ACCOUNT.snowflakecomputing.com/api/v2/statements/" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"statement": "CALL AI_FUNCTIONS_LAB.LAB.ANALYZE_TEXT(?)",
       "bindings": {"1": {"type":"TEXT","value":"Your text here"}},
       "warehouse": "AI_LAB_WH", "role": "AI_LAB_CONSUMER"}'
```

### SPCS REST API (Pattern 2 — production-grade)

```bash
curl -X POST "https://<spcs-endpoint>/v1/analyze" \
  -H "Content-Type: application/json" \
  -d '{"text": "Your text here", "categories": ["billing","technical"]}'
```

## Teardown

```bash
snow sql -f sql/99_teardown.sql -c your-connection
```

## Automated Deployment

For teams that want to skip the step-by-step and deploy everything at once:

```bash
./scripts/deploy.sh your-admin-connection        # SQL API only
./scripts/deploy.sh your-admin-connection --spcs  # + SPCS container
```

## License

MIT

---

**Built with Snowflake Cortex AI | Workshop by [Marawen Charni](https://linkedin.com/in/mcharni)**
