# Cost & Monitoring

Track spending, set alerts, and optimize token usage.

---

## How Billing Works

AI SQL functions bill on **credits per token** (input + output). The warehouse processes the SQL parsing only. The actual AI inference is serverless.

| Function | Billed On |
|----------|-----------|
| AI_COMPLETE, AI_CLASSIFY, AI_FILTER, AI_AGG | Input + output tokens |
| AI_EMBED, AI_SIMILARITY | Input tokens only |
| AI_PARSE_DOCUMENT | Per page (970 tokens/page) |
| AI_EXTRACT | Pages + output tokens |
| AI_TRANSCRIBE | 50 tokens/second of audio |
| SUMMARIZE, AI_TRANSLATE, AI_SENTIMENT | Input + output tokens |
| AI_REDACT | Input + output tokens |

**Token approximation:** ~4 characters = 1 token

---

## Built-In Monitoring Views

Deployed with `01_api_objects.sql`:

### V_API_USAGE (Hourly Aggregation)

```sql
SELECT * FROM AI_SERVICES.PUBLIC.V_API_USAGE
ORDER BY hour DESC
LIMIT 24;
```

| Column | Description |
|--------|-------------|
| hour | Truncated timestamp |
| procedure_name | Which API was called |
| call_count | Number of calls |
| avg_input_length | Average text length |
| avg_latency_ms | Average response time |
| success_count | Successful calls |
| error_count | Failed calls |

### V_API_USERS (Per-User Breakdown)

```sql
SELECT * FROM AI_SERVICES.PUBLIC.V_API_USERS
ORDER BY total_calls DESC;
```

---

## Cortex-Level Cost Tracking

Account-wide token and credit consumption:

```sql
-- Daily cost report (last 7 days)
SELECT 
    DATE_TRUNC('day', START_TIME) AS day,
    FUNCTION_NAME,
    MODEL_NAME,
    COUNT(*) AS calls,
    SUM(TOKENS_SENT) AS input_tokens,
    SUM(TOKENS_RECEIVED) AS output_tokens,
    SUM(TOKEN_CREDITS) AS credits_consumed
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1, 2, 3
ORDER BY credits_consumed DESC;
```

```sql
-- Top consumers (by user)
SELECT 
    USER_NAME,
    COUNT(*) AS calls,
    SUM(TOKEN_CREDITS) AS total_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(day, -30, CURRENT_TIMESTAMP())
GROUP BY 1
ORDER BY total_credits DESC;
```

```sql
-- Cost per procedure (via audit log + cortex history JOIN)
SELECT 
    l.PROCEDURE_NAME,
    COUNT(*) AS calls,
    AVG(l.EXECUTION_MS) AS avg_latency,
    SUM(l.INPUT_LENGTH) / 4 AS est_input_tokens
FROM AI_SERVICES.INTERNAL.API_CALL_LOG l
WHERE l.CALLED_AT > DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1
ORDER BY calls DESC;
```

---

## Resource Monitor (Credit Cap)

Prevent runaway costs:

```sql
USE ROLE ACCOUNTADMIN;

CREATE RESOURCE MONITOR AI_SERVICES_MONITOR
    WITH CREDIT_QUOTA = 50  -- Monthly limit
    FREQUENCY = MONTHLY
    START_TIMESTAMP = IMMEDIATELY
    TRIGGERS
        ON 50 PERCENT DO NOTIFY
        ON 75 PERCENT DO NOTIFY
        ON 90 PERCENT DO NOTIFY
        ON 100 PERCENT DO SUSPEND;

ALTER WAREHOUSE AI_SERVICES_WH SET RESOURCE_MONITOR = AI_SERVICES_MONITOR;
```

---

## Cost Optimization Tips

### 1. Use the Cheapest Model That Works

| Task | Recommended Model | Credit Cost |
|------|------------------|-------------|
| Classification | llama3.1-8b | $ |
| Sentiment | AI_SENTIMENT (native) | $ |
| Summarization | SUMMARIZE (native) | $ |
| Complex analysis | llama3.1-70b | $$ |
| Reasoning/generation | claude-sonnet-4-6 | $$$ |

### 2. Truncate Input

Most tasks don't need the full text:

```sql
-- In procedures, truncate before AI call:
SET safe_text = LEFT(p_text, 5000);  -- Max 5K chars = ~1250 tokens
```

### 3. Cache Results

Don't re-analyze the same text:

```sql
CREATE TABLE AI_SERVICES.INTERNAL.RESULT_CACHE (
    INPUT_HASH VARCHAR PRIMARY KEY,
    RESULT VARIANT,
    CACHED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Check cache before calling AI
SELECT RESULT FROM RESULT_CACHE WHERE INPUT_HASH = MD5(p_text);
```

### 4. Use Native Functions Over AI_COMPLETE

| Instead of | Use |
|------------|-----|
| `AI_COMPLETE('classify as positive/negative...')` | `AI_CLASSIFY(text, ['positive','negative'])` |
| `AI_COMPLETE('what is the sentiment...')` | `AI_SENTIMENT(text)` |
| `AI_COMPLETE('summarize...')` | `SUMMARIZE(text)` |
| `AI_COMPLETE('translate to English...')` | `AI_TRANSLATE(text, '', 'en')` |

Native functions are optimized and often cheaper than prompting AI_COMPLETE.

### 5. Batch Processing with LIMIT

Always test on small batches first:

```sql
-- Development: 5 rows
SELECT AI_CLASSIFY(text, [...]) FROM table LIMIT 5;

-- Staging: 100 rows
SELECT AI_CLASSIFY(text, [...]) FROM table LIMIT 100;

-- Production: full table (only after verifying)
SELECT AI_CLASSIFY(text, [...]) FROM table;
```

---

## Alerting (Snowsight)

Set up email alerts when costs spike:

1. Open Snowsight > Admin > Cost Management
2. Create a budget for `AI_SERVICES_WH`
3. Set threshold alerts (50%, 75%, 90%)
4. Add notification contacts

Or use Tasks for custom alerting:

```sql
CREATE TASK AI_COST_ALERT
    WAREHOUSE = AI_SERVICES_WH
    SCHEDULE = 'USING CRON 0 8 * * * UTC'  -- Daily at 8 AM
AS
BEGIN
    -- Alert if yesterday's cost exceeded threshold
    LET daily_credits FLOAT := (
        SELECT SUM(TOKEN_CREDITS)
        FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
        WHERE START_TIME > DATEADD(day, -1, CURRENT_TIMESTAMP())
    );
    
    IF (daily_credits > 10.0) THEN
        -- Log alert (or send via notification integration)
        INSERT INTO AI_SERVICES.INTERNAL.API_CALL_LOG 
            (PROCEDURE_NAME, RESULT_STATUS, INPUT_TEXT)
        VALUES ('COST_ALERT', 'WARNING', 'Daily credits: ' || daily_credits::VARCHAR);
    END IF;
END;
```

---

**Back to:** [Wiki Index](00-index.md)
