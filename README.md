# AI SQL Functions as APIs

**Expose Snowflake Cortex AI SQL Functions as REST APIs for third-party consumption.**

Companion code for the Medium article: *"Snowflake AI SQL Functions: Why They Exist, and How to Expose Them as APIs"*

## What This Does

Deploys a complete AI services layer in your Snowflake account with:
- 14 Cortex AI functions wrapped as reusable SQL functions
- 5 API procedures callable via Snowflake SQL API (Pattern 1+3)
- A FastAPI container deployable to SPCS (Pattern 2)
- Proper RBAC with least-privilege roles
- Audit logging for all API calls
- One-command setup and teardown

## Documentation (Wiki)

| Page | Description |
|------|-------------|
| [Deployment Guide](docs/01-deployment-guide.md) | Step-by-step setup for all 3 patterns |
| [RBAC Model](docs/02-rbac-model.md) | Role hierarchy, grants, security architecture |
| [Function Reference](docs/03-function-reference.md) | All 14 AI functions with syntax |
| [API Reference](docs/04-api-reference.md) | Procedure specs + REST endpoints |
| [Troubleshooting](docs/05-troubleshooting.md) | Common errors and fixes |
| [Cost & Monitoring](docs/06-cost-monitoring.md) | Token pricing, alerts, optimization |

## Architecture

```
                    ACCOUNTADMIN
                         |
                    SYSADMIN
                         |
                 AI_SERVICES_ADMIN ←── deploys, manages
                    /          \
         AI_SERVICES_API    AI_SERVICES_CONSUMER ←── external callers
                |
        SNOWFLAKE.CORTEX_USER
```

| Role | Can Do | Cannot Do |
|------|--------|-----------|
| `AI_SERVICES_ADMIN` | Deploy, alter, monitor | N/A (full control) |
| `AI_SERVICES_API` | Execute AI functions | DDL, drop objects |
| `AI_SERVICES_CONSUMER` | Call procedures only | Direct AI function access |

## Quick Start

### Prerequisites

- Snowflake account (any edition with Cortex access)
- [Snow CLI](https://docs.snowflake.com/en/developer-guide/snowflake-cli) installed
- A connection with ACCOUNTADMIN role

### Deploy (2 minutes)

```bash
# Clone
git clone https://github.com/mcharni76/ai-sql-functions.git
cd ai-sql-functions

# Deploy (SQL API patterns only)
./scripts/deploy.sh my-admin-connection

# Deploy with SPCS container (requires Docker)
./scripts/deploy.sh my-admin-connection --spcs
```

### Test

```bash
# Pattern 3: Stored Procedure via Snow CLI
snow sql -q "CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT('The product broke after one day')" -c my-conn

# Pattern 1: Direct SQL via SQL API (curl)
curl -X POST "https://YOUR_ACCOUNT.snowflakecomputing.com/api/v2/statements/" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "statement": "CALL AI_SERVICES.PUBLIC.CLASSIFY(?, ?)",
    "bindings": {
      "1": {"type": "TEXT", "value": "I need help with billing"},
      "2": {"type": "ARRAY", "value": "[\"billing\",\"technical\",\"general\"]"}
    },
    "warehouse": "AI_SERVICES_WH",
    "database": "AI_SERVICES",
    "schema": "PUBLIC"
  }'
```

### Teardown

```bash
snow sql -f sql/99_teardown.sql -c my-admin-connection
```

## Project Structure

```
ai-sql-functions/
├── sql/
│   ├── 00_setup.sql           # RBAC + database + warehouse + compute pool
│   ├── 01_api_objects.sql     # Functions, procedures, monitoring views
│   └── 99_teardown.sql        # Clean removal of everything
├── spcs/
│   ├── app.py                 # FastAPI application (Pattern 2)
│   ├── Dockerfile             # Container definition
│   └── requirements.txt       # Python dependencies
├── scripts/
│   └── deploy.sh             # One-command deployment automation
├── docs/                      # Wiki documentation
│   ├── 00-index.md           # Wiki home page
│   ├── 01-deployment-guide.md # Step-by-step for all patterns
│   ├── 02-rbac-model.md      # Security architecture
│   ├── 03-function-reference.md # All 14 AI functions
│   ├── 04-api-reference.md   # Procedure + REST specs
│   ├── 05-troubleshooting.md # Common errors + fixes
│   └── 06-cost-monitoring.md # Pricing, alerts, optimization
├── article-ai-sql-functions-as-apis.md  # Full Medium article
├── diagram-prompts.md         # Gemini image generation prompts
├── linkedin-post.md           # Companion LinkedIn post
└── README.md                  # This file
```

## API Reference

### Procedures (Pattern 1+3: SQL API)

| Procedure | Parameters | Returns |
|-----------|-----------|---------|
| `ANALYZE_TEXT` | text, [categories], [aspects] | sentiment + category + redacted + summary |
| `CLASSIFY` | text, [categories] | label |
| `REDACT` | text | redacted text |
| `TRANSLATE` | text, [target_lang], [source_lang] | translated text |
| `COMPARE_TEXTS` | text1, text2 | similarity score (0-1) |

### REST Endpoints (Pattern 2: SPCS)

| Method | Endpoint | Body | Returns |
|--------|----------|------|---------|
| POST | `/v1/analyze` | `{text, categories?, aspects?}` | Full analysis object |
| POST | `/v1/classify` | `{text, categories}` | `{label}` |
| POST | `/v1/redact` | `{text}` | `{redacted}` |
| POST | `/v1/translate` | `{text, target_language, source_language?}` | `{translated}` |
| POST | `/v1/similarity` | `{text1, text2}` | `{similarity}` |
| POST | `/v1/embed` | `{text}` | `{vector}` |
| GET | `/health` | - | `{status: "healthy"}` |

## RBAC Model

The deployment creates three roles following least-privilege principles:

### AI_SERVICES_ADMIN
- Full DDL on AI_SERVICES database
- Deploy and manage SPCS services
- View monitoring/audit data
- Inherits API + CONSUMER capabilities

### AI_SERVICES_API
- Execute all AI functions (via SNOWFLAKE.CORTEX_USER)
- Read/write to internal tables
- Used as the SPCS service identity
- No DDL privileges

### AI_SERVICES_CONSUMER
- CALL procedures only (not direct AI functions)
- No direct table/view access
- Designed for: SQL API callers, external integrations, partner systems
- Cannot bypass procedure-level input validation

### Why This Matters

```
CONSUMER calls ANALYZE_TEXT('text') 
  → Procedure validates input (length, null checks)
  → Procedure calls AI_CLASSIFY, AI_SENTIMENT, AI_REDACT (as OWNER)
  → Result logged to INTERNAL.API_CALL_LOG
  → Structured response returned

CONSUMER cannot:
  → Call AI_CLASSIFY directly
  → Access raw tables
  → Bypass validation
  → Avoid audit logging
```

## Cost Monitoring

```sql
-- Built-in usage view
SELECT * FROM AI_SERVICES.PUBLIC.V_API_USAGE ORDER BY hour DESC LIMIT 20;

-- Per-user breakdown
SELECT * FROM AI_SERVICES.PUBLIC.V_API_USERS ORDER BY total_calls DESC;

-- Cortex token costs (account-level)
SELECT 
    DATE_TRUNC('day', START_TIME) AS day,
    FUNCTION_NAME,
    SUM(TOKEN_CREDITS) AS credits
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1, 2
ORDER BY credits DESC;
```

## Security Considerations

- All AI functions run inside Snowflake (zero data egress)
- RBAC policies apply to AI function inputs/outputs
- Row Access Policies + Masking Policies are enforced
- Procedures use `EXECUTE AS OWNER` (callers don't need direct AI access)
- Audit log captures every call with user, role, IP, and latency
- SPCS container reads OAuth token from service identity (no stored credentials)

## License

MIT. Use freely.

---

**Built with Snowflake Cortex AI | Article by [Marawen Charni](https://linkedin.com/in/mcharni)**
