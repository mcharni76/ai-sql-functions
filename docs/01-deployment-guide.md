# Deployment Guide

Step-by-step instructions to deploy AI SQL Functions as APIs in any Snowflake account.

---

## Overview

Three deployment patterns, each building on the previous:

| Pattern | What You Get | Time | Requires |
|---------|-------------|------|----------|
| 1. SQL API | Call procedures via HTTP REST | 2 min | Snow CLI + ACCOUNTADMIN |
| 2. SPCS Container | Custom REST API with OpenAPI docs | 15 min | Pattern 1 + Docker |
| 3. Production | Pattern 2 + monitoring + alerting | 30 min | Pattern 2 + Snowsight |

---

## Pattern 1: SQL API (Recommended Start)

### Step 1: Clone the Repository

```bash
git clone https://github.com/mcharni76/ai-sql-functions.git
cd ai-sql-functions
```

### Step 2: Verify Your Connection

```bash
# List available connections
snow connection list

# Test your admin connection
snow sql -q "SELECT CURRENT_ACCOUNT(), CURRENT_ROLE()" -c your-admin-connection
```

Your connection must have **ACCOUNTADMIN** role for initial setup.

### Step 3: Run Automated Deployment

```bash
./scripts/deploy.sh your-admin-connection
```

This single command:
1. Creates `AI_SERVICES` database with PUBLIC and INTERNAL schemas
2. Creates `AI_SERVICES_WH` warehouse (XSMALL, auto-suspend 60s)
3. Creates 3 roles (`AI_SERVICES_ADMIN`, `AI_SERVICES_API`, `AI_SERVICES_CONSUMER`)
4. Establishes role hierarchy and grants
5. Grants `SNOWFLAKE.CORTEX_USER` database role for AI access
6. Enables cross-region inference
7. Creates image repository and compute pool (for future SPCS use)
8. Deploys 9 convenience functions + 5 API procedures
9. Creates monitoring views and audit table
10. Runs validation tests

### Step 4: Test

```bash
# Full analysis
snow sql -q "CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT('The product is terrible but support was helpful')" \
  -c your-admin-connection

# Classification
snow sql -q "CALL AI_SERVICES.PUBLIC.CLASSIFY('I need a refund', ARRAY_CONSTRUCT('billing','technical','general'))" \
  -c your-admin-connection

# PII Redaction
snow sql -q "CALL AI_SERVICES.PUBLIC.REDACT('Call Ahmed at ahmed@email.com or +966-555-1234')" \
  -c your-admin-connection
```

### Step 5: Call via SQL API (HTTP)

From any HTTP client (Postman, curl, your app):

```bash
# Get a token (using key-pair or PAT)
export SNOWFLAKE_TOKEN="your-token-here"
export SNOWFLAKE_ACCOUNT="your-account.snowflakecomputing.com"

# Call the ANALYZE_TEXT procedure
curl -X POST "https://$SNOWFLAKE_ACCOUNT/api/v2/statements/" \
  -H "Authorization: Bearer $SNOWFLAKE_TOKEN" \
  -H "Content-Type: application/json" \
  -H "X-Snowflake-Authorization-Token-Type: KEYPAIR_JWT" \
  -d '{
    "statement": "CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT(?)",
    "bindings": {
      "1": {"type": "TEXT", "value": "The delivery was late and the package was damaged"}
    },
    "warehouse": "AI_SERVICES_WH",
    "database": "AI_SERVICES",
    "schema": "PUBLIC",
    "role": "AI_SERVICES_CONSUMER"
  }'
```

---

## Pattern 2: SPCS Container (Production REST API)

### Prerequisites
- Pattern 1 completed
- Docker installed locally
- `snow spcs` commands available

### Step 1: Deploy with SPCS Flag

```bash
./scripts/deploy.sh your-admin-connection --spcs
```

This additionally:
1. Builds the FastAPI Docker image from `spcs/`
2. Pushes to Snowflake image repository
3. Creates the SPCS service with public endpoint
4. Waits for endpoint to become ready

### Step 2: Get Your Endpoint URL

```bash
snow sql -q "SHOW ENDPOINTS IN SERVICE AI_SERVICES.INTERNAL.AI_API_SERVICE" \
  -c your-admin-connection
```

Copy the `ingress_url` value.

### Step 3: Test REST Endpoints

```bash
ENDPOINT="https://<your-ingress-url>"

# Health check
curl "$ENDPOINT/health"

# Classify
curl -X POST "$ENDPOINT/v1/classify" \
  -H "Content-Type: application/json" \
  -d '{"text": "I need help with my billing", "categories": ["billing","technical","general"]}'

# Full analysis
curl -X POST "$ENDPOINT/v1/analyze" \
  -H "Content-Type: application/json" \
  -d '{"text": "Ahmed (ahmed@co.com) says quality is poor but delivery was fast"}'

# Similarity
curl -X POST "$ENDPOINT/v1/similarity" \
  -H "Content-Type: application/json" \
  -d '{"text1": "I love this product", "text2": "This product is amazing"}'
```

### Step 4: OpenAPI Documentation

Navigate to `https://<your-ingress-url>/docs` for auto-generated Swagger UI.

---

## Pattern 3: Production Hardening

After Pattern 1 or 2 is working:

### Add a Service User for API Callers

```sql
USE ROLE SECURITYADMIN;

-- Create a service user (no interactive login)
CREATE USER IF NOT EXISTS AI_API_CALLER
    TYPE = SERVICE
    DEFAULT_ROLE = AI_SERVICES_CONSUMER
    DEFAULT_WAREHOUSE = AI_SERVICES_WH;

GRANT ROLE AI_SERVICES_CONSUMER TO USER AI_API_CALLER;
```

### Set Up Key-Pair Authentication

```bash
# Generate key pair
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out ai_api_rsa_key.p8 -nocrypt
openssl rsa -in ai_api_rsa_key.p8 -pubout -out ai_api_rsa_key.pub

# Assign public key to user
snow sql -q "ALTER USER AI_API_CALLER SET RSA_PUBLIC_KEY='$(cat ai_api_rsa_key.pub | grep -v "^---" | tr -d "\n")'" \
  -c your-admin-connection
```

### Add Network Policy (IP Allowlist)

```sql
USE ROLE SECURITYADMIN;

CREATE NETWORK POLICY IF NOT EXISTS AI_API_NETWORK_POLICY
    ALLOWED_IP_LIST = ('203.0.113.0/24', '198.51.100.0/24')  -- Your app IPs
    COMMENT = 'Restrict AI API access to known IPs';

ALTER USER AI_API_CALLER SET NETWORK_POLICY = AI_API_NETWORK_POLICY;
```

### Enable Cost Alerts

```sql
USE ROLE ACCOUNTADMIN;

-- Create resource monitor for AI services warehouse
CREATE RESOURCE MONITOR IF NOT EXISTS AI_SERVICES_MONITOR
    WITH CREDIT_QUOTA = 100  -- Monthly credit limit
    TRIGGERS
        ON 75 PERCENT DO NOTIFY
        ON 90 PERCENT DO NOTIFY
        ON 100 PERCENT DO SUSPEND;

ALTER WAREHOUSE AI_SERVICES_WH SET RESOURCE_MONITOR = AI_SERVICES_MONITOR;
```

---

## Teardown

Remove everything with one command:

```bash
snow sql -f sql/99_teardown.sql -c your-admin-connection
```

This drops:
- SPCS service (if deployed)
- Compute pool
- Database (cascades all objects)
- Warehouse
- All 3 roles

---

## Verification Checklist

After deployment, verify:

| Check | Command | Expected |
|-------|---------|----------|
| Database exists | `SHOW DATABASES LIKE 'AI_SERVICES'` | 1 row |
| Roles exist | `SHOW ROLES LIKE 'AI_SERVICES%'` | 3 rows |
| AI access works | `SELECT AI_CLASSIFY('test', ['a','b'])` | JSON result |
| Procedures exist | `SHOW PROCEDURES IN AI_SERVICES.PUBLIC` | 5+ rows |
| Audit logging | `SELECT COUNT(*) FROM AI_SERVICES.INTERNAL.API_CALL_LOG` | 0+ rows |
| Monitoring view | `SELECT * FROM AI_SERVICES.PUBLIC.V_API_USAGE` | Works (may be empty) |

---

**Next:** [RBAC Model](02-rbac-model.md) for detailed security architecture.
