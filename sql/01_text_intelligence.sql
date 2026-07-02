/*
================================================================================
LAB 01: TEXT INTELLIGENCE
================================================================================
AI_COMPLETE | AI_CLASSIFY | AI_FILTER | AI_SENTIMENT | AI_REDACT

Duration: 30 minutes
Run as: AI_LAB_ADMIN

LEARNING OBJECTIVES:
1. Use AI_COMPLETE for LLM-powered text analysis
2. Classify tickets with AI_CLASSIFY (zero training)
3. Filter rows with natural language using AI_FILTER
4. Score sentiment numerically with AI_SENTIMENT
5. Mask PII with AI_REDACT for compliance

VALUE DEMONSTRATED:
- Replace 5 Python libraries with 5 SQL functions
- No model training, no API keys, no infrastructure
- Same RBAC/governance applies to AI outputs
================================================================================
*/

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;


-- ============================================================================
-- 1. AI_COMPLETE — Ask an LLM anything
-- ============================================================================

-- Basic completion
SELECT AI_COMPLETE(
    'llama3.1-8b',
    'What are the top 3 reasons customers contact support?'
) AS response;

-- Analyze a real ticket
SELECT 
    TICKET_ID,
    AI_COMPLETE(
        'llama3.1-8b',
        PROMPT('Analyze this support ticket. Identify: issue, urgency (HIGH/MED/LOW), department.
Ticket: "{0}"', TEXT),
        {'temperature': 0, 'max_tokens': 100}
    )::VARCHAR AS analysis
FROM SUPPORT_TICKETS
WHERE TICKET_ID = 'T004';


-- ============================================================================
-- 2. AI_CLASSIFY — Zero-shot classification
-- ============================================================================

-- Classify every ticket into categories (no training required)
SELECT 
    TICKET_ID,
    TEXT,
    AI_CLASSIFY(TEXT, ARRAY_CONSTRUCT(
        'billing', 'technical', 'account_access', 'product_feedback', 'praise'
    )):labels[0]::VARCHAR AS category
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
LIMIT 5;

-- Update the table with AI-generated categories
UPDATE SUPPORT_TICKETS
SET CATEGORY = AI_CLASSIFY(TEXT, ARRAY_CONSTRUCT(
    'billing', 'technical', 'account_access', 'product_feedback', 'praise'
)):labels[0]::VARCHAR
WHERE LANGUAGE = 'en';

SELECT TICKET_ID, CATEGORY, LEFT(TEXT, 60) AS preview
FROM SUPPORT_TICKETS WHERE LANGUAGE = 'en';


-- ============================================================================
-- 3. AI_FILTER — Natural language WHERE clause
-- ============================================================================

-- Find tickets that mention money or financial issues
SELECT TICKET_ID, LEFT(TEXT, 80) AS preview
FROM SUPPORT_TICKETS
WHERE AI_FILTER(PROMPT('This text mentions money, billing, or financial issues: {0}', TEXT));

-- Find urgent tickets that need escalation
SELECT TICKET_ID, RATING, LEFT(TEXT, 80) AS preview
FROM SUPPORT_TICKETS
WHERE AI_FILTER(PROMPT('This customer sounds angry and might churn: {0}', TEXT))
ORDER BY RATING ASC;


-- ============================================================================
-- 4. AI_SENTIMENT — Numeric scoring for aggregation
-- ============================================================================

-- Score every ticket
SELECT 
    TICKET_ID,
    RATING,
    AI_SENTIMENT(TEXT, ARRAY_CONSTRUCT('quality', 'service', 'urgency')) AS sentiment
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
LIMIT 5;

-- Aggregate sentiment by channel (only possible because it returns NUMBERS)
SELECT 
    CHANNEL,
    COUNT(*) AS tickets,
    ROUND(AVG(AI_SENTIMENT(TEXT):categories[0]:sentiment::FLOAT), 2) AS avg_sentiment
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
GROUP BY CHANNEL;


-- ============================================================================
-- 5. AI_REDACT — PII masking for compliance
-- ============================================================================

-- See what PII exists in tickets
SELECT 
    TICKET_ID,
    TEXT AS original,
    AI_REDACT(TEXT) AS redacted
FROM SUPPORT_TICKETS
WHERE TICKET_ID IN ('T004', 'T006', 'T009', 'T015');

-- Create a safe view (analysts never see PII)
CREATE OR REPLACE VIEW V_TICKETS_SAFE AS
SELECT
    TICKET_ID,
    CREATED_AT,
    CHANNEL,
    CATEGORY,
    AI_REDACT(TEXT) AS TEXT,
    LANGUAGE,
    RATING
FROM SUPPORT_TICKETS;

SELECT * FROM V_TICKETS_SAFE LIMIT 5;


-- ============================================================================
-- VALUE CHECK: What just happened?
-- ============================================================================
/*
In 30 minutes you:
  ✓ Analyzed tickets with an LLM (AI_COMPLETE)
  ✓ Classified 15 tickets into 5 categories (AI_CLASSIFY) — zero training
  ✓ Filtered by intent using plain English (AI_FILTER)
  ✓ Scored sentiment numerically for dashboards (AI_SENTIMENT)
  ✓ Masked all PII for GDPR/PDPL compliance (AI_REDACT)

Traditional approach: 3 Python services, OpenAI API, Presidio, 2-3 weeks.
This approach: 5 SQL functions, 30 minutes, zero infrastructure.

NEXT: Lab 02 — Document Intelligence
*/
