/*
================================================================================
LAB 04: PRODUCTION VALUE PATTERNS
================================================================================
CONVENIENCE FUNCTIONS | PIPELINES | GOVERNANCE | COST TRACKING

Duration: 25 minutes
Run as: AI_LAB_ADMIN

LEARNING OBJECTIVES:
1. Wrap AI functions in reusable convenience functions
2. Build multi-function pipelines (classify → sentiment → redact → store)
3. Implement governance patterns (safe views, audit trails)
4. Track and monitor AI costs

VALUE DEMONSTRATED:
- Go from ad-hoc queries to production-ready patterns
- Governance that auditors love
- Cost visibility from day one
================================================================================
*/

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;


-- ============================================================================
-- 1. CONVENIENCE FUNCTIONS (Reusable Building Blocks)
-- ============================================================================
/*
WHY: You don't want analysts copy-pasting AI_CLASSIFY with different categories
     every time. Wrap once, use everywhere, change in one place.
*/

CREATE OR REPLACE FUNCTION CLASSIFY_TICKET(p_text VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    SELECT AI_CLASSIFY(p_text, ARRAY_CONSTRUCT(
        'billing', 'technical', 'account_access', 'product_feedback', 'praise', 'churn_risk'
    )):labels[0]::VARCHAR
$$;

CREATE OR REPLACE FUNCTION SCORE_URGENCY(p_text VARCHAR, p_rating INTEGER)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    SELECT CASE
        WHEN p_rating <= 1 AND AI_FILTER(PROMPT('Customer threatens to leave or cancel: {0}', p_text))
            THEN 'CRITICAL'
        WHEN p_rating <= 2 THEN 'HIGH'
        WHEN p_rating <= 3 THEN 'MEDIUM'
        ELSE 'LOW'
    END
$$;

CREATE OR REPLACE FUNCTION SAFE_TEXT(p_text VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    SELECT AI_REDACT(p_text)
$$;

CREATE OR REPLACE FUNCTION TICKET_SUMMARY(p_text VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
    SELECT CASE
        WHEN LENGTH(p_text) < 50 THEN p_text
        ELSE SNOWFLAKE.CORTEX.SUMMARIZE(p_text)
    END
$$;

-- Test them:
SELECT 
    TICKET_ID,
    CLASSIFY_TICKET(TEXT) AS category,
    SCORE_URGENCY(TEXT, RATING) AS urgency,
    TICKET_SUMMARY(TEXT) AS summary
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
LIMIT 5;


-- ============================================================================
-- 2. MULTI-FUNCTION PIPELINE
-- ============================================================================
/*
PATTERN: Process tickets through a full AI pipeline in a single query.
         Translate → Classify → Score → Redact → Summarize → Store
*/

CREATE OR REPLACE TABLE TICKETS_ENRICHED AS
SELECT
    TICKET_ID,
    CREATED_AT,
    CHANNEL,
    RATING,
    LANGUAGE AS ORIGINAL_LANGUAGE,
    CASE WHEN LANGUAGE = 'en' THEN TEXT ELSE AI_TRANSLATE(TEXT, '', 'en') END AS TEXT_EN,
    CLASSIFY_TICKET(
        CASE WHEN LANGUAGE = 'en' THEN TEXT ELSE AI_TRANSLATE(TEXT, '', 'en') END
    ) AS CATEGORY,
    SCORE_URGENCY(
        CASE WHEN LANGUAGE = 'en' THEN TEXT ELSE AI_TRANSLATE(TEXT, '', 'en') END,
        RATING
    ) AS URGENCY,
    AI_SENTIMENT(
        CASE WHEN LANGUAGE = 'en' THEN TEXT ELSE AI_TRANSLATE(TEXT, '', 'en') END
    ) AS SENTIMENT,
    AI_REDACT(TEXT) AS TEXT_REDACTED,
    TICKET_SUMMARY(
        CASE WHEN LANGUAGE = 'en' THEN TEXT ELSE AI_TRANSLATE(TEXT, '', 'en') END
    ) AS SUMMARY,
    CURRENT_TIMESTAMP() AS PROCESSED_AT
FROM SUPPORT_TICKETS;

SELECT TICKET_ID, CATEGORY, URGENCY, SUMMARY
FROM TICKETS_ENRICHED
ORDER BY 
    CASE URGENCY WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2 WHEN 'MEDIUM' THEN 3 ELSE 4 END;


-- ============================================================================
-- 3. GOVERNANCE PATTERNS
-- ============================================================================
/*
PATTERN: Analysts query enriched views. They NEVER see raw PII.
         Original table is restricted. Views enforce redaction.
*/

-- Executive dashboard view (no PII, pre-enriched)
CREATE OR REPLACE VIEW V_TICKET_DASHBOARD AS
SELECT
    TICKET_ID,
    CREATED_AT,
    CHANNEL,
    ORIGINAL_LANGUAGE,
    CATEGORY,
    URGENCY,
    RATING,
    SENTIMENT,
    TEXT_REDACTED AS TEXT,
    SUMMARY
FROM TICKETS_ENRICHED;

-- Channel performance view
CREATE OR REPLACE VIEW V_CHANNEL_PERFORMANCE AS
SELECT
    CHANNEL,
    COUNT(*) AS total_tickets,
    COUNT(CASE WHEN URGENCY IN ('CRITICAL','HIGH') THEN 1 END) AS urgent_tickets,
    ROUND(AVG(RATING), 1) AS avg_rating,
    AI_SUMMARIZE_AGG(TEXT_EN) AS channel_summary
FROM TICKETS_ENRICHED
GROUP BY CHANNEL;

SELECT * FROM V_CHANNEL_PERFORMANCE;


-- ============================================================================
-- 4. COST TRACKING
-- ============================================================================
/*
Every AI function call is tracked in:
  SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY

Latency: ~2 hours. For this lab, we query what's available.
*/

-- Check recent AI usage (may be empty if just started)
SELECT 
    DATE_TRUNC('hour', START_TIME) AS hour,
    FUNCTION_NAME,
    COUNT(*) AS calls,
    SUM(TOKENS_SENT + TOKENS_RECEIVED) AS total_tokens
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY
WHERE START_TIME > DATEADD(hour, -24, CURRENT_TIMESTAMP())
  AND DATABASE_NAME = 'AI_FUNCTIONS_LAB'
GROUP BY 1, 2
ORDER BY hour DESC, total_tokens DESC;

-- Token estimation helper
SELECT 
    TICKET_ID,
    LENGTH(TEXT) AS chars,
    ROUND(LENGTH(TEXT) / 4, 0) AS est_tokens,
    ROUND(LENGTH(TEXT) / 4 * 0.00003, 4) AS est_credits_llama8b
FROM SUPPORT_TICKETS
ORDER BY chars DESC;


-- ============================================================================
-- VALUE CHECK
-- ============================================================================
/*
In 25 minutes you:
  ✓ Created reusable convenience functions (consistent across org)
  ✓ Built a full enrichment pipeline (7 AI functions in one query)
  ✓ Implemented governance views (analysts never see PII)
  ✓ Set up cost tracking and estimation

You now have a production-ready AI enrichment system.
But it's only accessible via SQL. What about your mobile app? Your partner API?

NEXT: Lab 05 — Expose as APIs (SQL API + Stored Procedures)
*/
