# RBAC Model

Complete security architecture for the AI Services deployment.

---

## Design Principles

1. **Least privilege** — Each role has only what it needs
2. **Separation of duties** — Admin, API runtime, and consumers are distinct
3. **Defense in depth** — Consumers cannot bypass procedure-level controls
4. **Auditability** — Every call logged with user, role, IP, timestamp
5. **EXECUTE AS OWNER** — Procedures run with ADMIN's privileges, not caller's

---

## Role Hierarchy

```
                        ACCOUNTADMIN
                             |
                        SYSADMIN
                             |
                    AI_SERVICES_ADMIN ←── Human: deploys, monitors, manages
                       /          \
            AI_SERVICES_API    AI_SERVICES_CONSUMER ←── Apps/Partners: call procedures
                   |
           SNOWFLAKE.CORTEX_USER (database role, required for AI functions)
```

---

## Role Definitions

### AI_SERVICES_ADMIN

**Who uses it:** Your team (data engineers, platform engineers)

**Can do:**
- CREATE/ALTER/DROP any object in AI_SERVICES database
- Deploy and manage SPCS services
- View audit logs and monitoring data
- Grant/revoke access to other roles
- All capabilities of API and CONSUMER roles (via inheritance)

**Grants:**
```sql
GRANT ALL PRIVILEGES ON SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_ADMIN;
GRANT ALL PRIVILEGES ON SCHEMA AI_SERVICES.INTERNAL TO ROLE AI_SERVICES_ADMIN;
GRANT CREATE SCHEMA ON DATABASE AI_SERVICES TO ROLE AI_SERVICES_ADMIN;
GRANT USAGE ON WAREHOUSE AI_SERVICES_WH TO ROLE AI_SERVICES_ADMIN;
GRANT USAGE ON COMPUTE POOL AI_SERVICES_POOL TO ROLE AI_SERVICES_ADMIN;
```

---

### AI_SERVICES_API

**Who uses it:** SPCS service container (via OAuth token)

**Can do:**
- Execute AI functions (via SNOWFLAKE.CORTEX_USER)
- Read/write internal tables (audit log)
- Call all functions and procedures

**Cannot do:**
- DDL (CREATE, ALTER, DROP)
- Access objects outside AI_SERVICES
- Manage roles or grants

**Grants:**
```sql
GRANT USAGE ON DATABASE AI_SERVICES TO ROLE AI_SERVICES_API;
GRANT USAGE ON SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_API;
GRANT USAGE ON ALL FUNCTIONS IN SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_API;
GRANT USAGE ON FUTURE FUNCTIONS IN SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_API;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE AI_SERVICES_API;
GRANT INSERT ON TABLE AI_SERVICES.INTERNAL.API_CALL_LOG TO ROLE AI_SERVICES_API;
```

---

### AI_SERVICES_CONSUMER

**Who uses it:** External applications, partner systems, SQL API callers

**Can do:**
- CALL procedures in PUBLIC schema
- Use the warehouse for execution

**Cannot do:**
- Call AI functions directly (no CORTEX_USER)
- Access tables or views (except via procedure results)
- Execute arbitrary SQL against the database
- Bypass input validation in procedures

**Grants:**
```sql
GRANT USAGE ON DATABASE AI_SERVICES TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON ALL PROCEDURES IN SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON FUTURE PROCEDURES IN SCHEMA AI_SERVICES.PUBLIC TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON WAREHOUSE AI_SERVICES_WH TO ROLE AI_SERVICES_CONSUMER;
```

---

## Why CONSUMER Cannot Call AI Functions Directly

This is the critical security boundary:

```
CONSUMER calls ANALYZE_TEXT('text with PII')
  │
  ├── Procedure validates input:
  │     - Not NULL/empty
  │     - Under 50,000 chars
  │     - (Future: rate limit check)
  │
  ├── Procedure executes AI functions AS OWNER (AI_SERVICES_ADMIN):
  │     - AI_CLASSIFY(...)
  │     - AI_SENTIMENT(...)
  │     - AI_REDACT(...)
  │     - SUMMARIZE(...)
  │
  ├── Procedure logs the call:
  │     - User, role, IP
  │     - Input preview (first 200 chars)
  │     - Latency
  │
  └── Returns structured result to CONSUMER
```

**If CONSUMER had direct AI function access:**
- No input validation (could send 1M character strings, burning tokens)
- No audit trail (calls go directly to Cortex)
- No rate limiting (unbounded cost exposure)
- Could call expensive models (claude-opus-4-8 at 10x cost)

---

## EXECUTE AS OWNER

All procedures use `EXECUTE AS OWNER`:

```sql
CREATE PROCEDURE ANALYZE_TEXT(...)
EXECUTE AS OWNER  -- Runs with AI_SERVICES_ADMIN privileges
AS $$...$$;
```

This means:
- The procedure's internal AI function calls use ADMIN's CORTEX_USER access
- The CALLER (CONSUMER) doesn't need CORTEX_USER
- The caller's identity is still logged (via CURRENT_USER())

---

## Adding Users to Roles

### Grant to a Human User

```sql
USE ROLE SECURITYADMIN;
GRANT ROLE AI_SERVICES_CONSUMER TO USER partner_user;
```

### Create a Service User (for applications)

```sql
USE ROLE SECURITYADMIN;

CREATE USER my_app_user
    TYPE = SERVICE
    DEFAULT_ROLE = AI_SERVICES_CONSUMER
    DEFAULT_WAREHOUSE = AI_SERVICES_WH;

GRANT ROLE AI_SERVICES_CONSUMER TO USER my_app_user;
```

### Grant ADMIN to a Team Lead

```sql
USE ROLE SECURITYADMIN;
GRANT ROLE AI_SERVICES_ADMIN TO USER team_lead;
```

---

## Network Policies

Restrict which IPs can use the API:

```sql
CREATE NETWORK POLICY AI_API_NETWORK_POLICY
    ALLOWED_IP_LIST = ('10.0.0.0/8', '172.16.0.0/12')  -- Internal networks
    BLOCKED_IP_LIST = ()
    COMMENT = 'Restrict AI API to internal networks only';

-- Apply to specific users
ALTER USER my_app_user SET NETWORK_POLICY = AI_API_NETWORK_POLICY;
```

---

## Audit & Compliance

### What Gets Logged

Every procedure call writes to `AI_SERVICES.INTERNAL.API_CALL_LOG`:

| Column | Value |
|--------|-------|
| CALL_ID | UUID (unique per call) |
| CALLED_AT | Timestamp |
| PROCEDURE_NAME | Which API was called |
| INPUT_TEXT | First 200 chars of input |
| INPUT_LENGTH | Full input length |
| RESULT_STATUS | SUCCESS or ERROR |
| EXECUTION_MS | Latency |
| CALLER_ROLE | Role used |
| CALLER_USER | User identity |
| CALLER_IP | Source IP address |

### Cortex-Level Audit

Snowflake also logs all AI function calls at the account level:

```sql
SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(day, -7, CURRENT_TIMESTAMP())
ORDER BY START_TIME DESC;
```

---

## Security Checklist

| Check | Status | How to Verify |
|-------|--------|---------------|
| Roles follow least privilege | | `SHOW GRANTS TO ROLE AI_SERVICES_CONSUMER` |
| CONSUMER cannot call AI directly | | `USE ROLE AI_SERVICES_CONSUMER; SELECT AI_CLASSIFY('x',['a']);` should FAIL |
| Procedures use EXECUTE AS OWNER | | `DESC PROCEDURE ANALYZE_TEXT(...)` |
| Audit log captures calls | | `CALL ANALYZE_TEXT('test'); SELECT * FROM INTERNAL.API_CALL_LOG;` |
| Cross-region enabled | | `SHOW PARAMETERS LIKE 'CORTEX_ENABLED_CROSS_REGION'` |
| Warehouse auto-suspends | | `SHOW WAREHOUSES LIKE 'AI_SERVICES_WH'` |

---

**Next:** [Function Reference](03-function-reference.md)
