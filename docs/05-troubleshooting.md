# Troubleshooting

Common errors and their fixes.

---

## Setup Errors

### "Insufficient privileges to operate on database"

**Cause:** Connection doesn't have ACCOUNTADMIN or SYSADMIN.

**Fix:**
```bash
snow sql -q "SELECT CURRENT_ROLE()" -c your-connection
# If not ACCOUNTADMIN, switch:
snow sql -q "USE ROLE ACCOUNTADMIN" -c your-connection
```

---

### "SNOWFLAKE.CORTEX_USER does not exist"

**Cause:** Cortex AI is not available in your region.

**Fix:**
1. Check [regional availability](https://docs.snowflake.com/en/user-guide/snowflake-cortex/aisql-regional-availability)
2. Enable cross-region: `ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';`

---

### "Cannot create compute pool"

**Cause:** SPCS not available in your account/region, or missing ORGADMIN privileges.

**Fix:** Skip SPCS (Pattern 2) and use SQL API (Pattern 1+3) only:
```bash
./scripts/deploy.sh your-connection  # Without --spcs flag
```

---

## Runtime Errors

### "Unknown model name" or "Model not available"

**Cause:** The model isn't available in your region.

**Fix:**
```sql
-- Check which models are available
SELECT AI_COMPLETE('llama3.1-8b', 'test');     -- Usually available everywhere
SELECT AI_COMPLETE('llama3.1-70b', 'test');    -- Most regions
SELECT AI_COMPLETE('claude-sonnet-4-6', 'test'); -- Requires cross-region
```

Enable cross-region:
```sql
USE ROLE ACCOUNTADMIN;
ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';
```

---

### "argument 1 to function AI_COMPLETE needs to be constant"

**Cause:** Model name passed as a variable/column instead of a literal string.

**Fix:** Model names MUST be string literals in SQL. Use convenience functions that wrap this:
```sql
-- WRONG:
SELECT AI_COMPLETE(model_column, 'prompt') FROM table;

-- RIGHT (via our wrapper):
SELECT COMPLETE_TEXT('prompt', 'llama3.1-70b') FROM table;
```

---

### "USE AI FUNCTIONS privilege required"

**Cause:** Missing SNOWFLAKE.CORTEX_USER database role.

**Fix:**
```sql
USE ROLE SECURITYADMIN;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE AI_SERVICES_API;
```

---

### "AI_REDACT returned NULL"

**Cause:** Input text is NULL or the function couldn't detect any PII.

**Fix:** This is expected behavior. If no PII is found, AI_REDACT returns the original text unchanged. NULL input returns NULL.

---

### Procedure returns "ERROR: Input text is empty or null"

**Cause:** Called procedure with NULL or empty string.

**Fix:** Validate input before calling:
```bash
# Ensure text is not empty
curl -X POST ... -d '{"text": "actual content here"}'
```

---

## SPCS Errors

### "Service not ready" / Endpoint returns 503

**Cause:** Container still starting (takes 1-3 minutes).

**Fix:** Wait and check status:
```sql
SELECT SYSTEM$GET_SERVICE_STATUS('AI_SERVICES.INTERNAL.AI_API_SERVICE');
SHOW ENDPOINTS IN SERVICE AI_SERVICES.INTERNAL.AI_API_SERVICE;
```

---

### "Image not found" during SPCS deploy

**Cause:** Docker image wasn't pushed to the Snowflake repository.

**Fix:**
```bash
# Re-login and push
snow spcs image-registry login -c your-connection
docker push <repo-url>/ai_api:latest
```

---

### Container crashes (OOMKilled)

**Cause:** Instance too small for the workload.

**Fix:** Scale up the compute pool:
```sql
ALTER COMPUTE POOL AI_SERVICES_POOL SET INSTANCE_FAMILY = CPU_X64_S;
```

---

## SQL API Errors

### "JWT token is invalid"

**Cause:** Token expired or wrong key-pair.

**Fix:**
1. Regenerate token
2. Verify key-pair is assigned to user:
   ```sql
   DESC USER your_api_user;
   ```
3. Check token expiry (default: 60 min for JWT)

---

### "Statement timed out"

**Cause:** AI function call took too long (default 120s).

**Fix:** Set longer timeout in SQL API request:
```json
{"statement": "CALL ANALYZE_TEXT(?)", "timeout": 300}
```

Or reduce input size (shorter text = faster response).

---

## Cost Issues

### Unexpectedly high token consumption

**Diagnosis:**
```sql
SELECT 
    DATE_TRUNC('hour', START_TIME) AS hour,
    FUNCTION_NAME,
    COUNT(*) AS calls,
    SUM(TOKENS_SENT + TOKENS_RECEIVED) AS tokens
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(day, -1, CURRENT_TIMESTAMP())
GROUP BY 1, 2
ORDER BY tokens DESC;
```

**Common causes:**
1. Large input text (50K chars = ~12K tokens per call)
2. Using expensive models (claude-opus vs llama3.1-8b = 10x cost)
3. Calling AI functions in a loop without LIMIT

**Fix:** Add input truncation in procedures:
```sql
-- Truncate to 5000 chars before AI call
SET safe_text = LEFT(p_text, 5000);
```

---

## Verification Commands

Quick checks to verify everything works:

```bash
# 1. Connection works
snow sql -q "SELECT 1" -c your-connection

# 2. Role exists
snow sql -q "SHOW ROLES LIKE 'AI_SERVICES%'" -c your-connection

# 3. AI functions work
snow sql -q "SELECT AI_CLASSIFY('test', ARRAY_CONSTRUCT('a','b'))" -c your-connection

# 4. Procedures exist
snow sql -q "SHOW PROCEDURES IN AI_SERVICES.PUBLIC" -c your-connection

# 5. Audit logging works
snow sql -q "SELECT COUNT(*) FROM AI_SERVICES.INTERNAL.API_CALL_LOG" -c your-connection
```

---

**Next:** [Cost & Monitoring](06-cost-monitoring.md)
