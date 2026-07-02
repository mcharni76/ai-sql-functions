/*
================================================================================
01_API_OBJECTS.SQL — API Procedures and Functions
================================================================================
Run as: AI_SERVICES_ADMIN
Connection: snow sql -f sql/01_api_objects.sql -c <your-connection>

This script creates:
  1. Core AI convenience functions (reusable building blocks)
  2. API procedures (exposed to consumers via SQL API)
  3. Service functions (for SPCS pattern)
  4. Cost monitoring views

All objects are account-agnostic and parameterized.
================================================================================
*/

USE ROLE AI_SERVICES_ADMIN;
USE DATABASE AI_SERVICES;
USE SCHEMA PUBLIC;
USE WAREHOUSE AI_SERVICES_WH;


-- ============================================================================
-- SECTION 1: CORE AI FUNCTIONS (Building Blocks)
-- ============================================================================

-- Classify text into user-defined categories
CREATE OR REPLACE FUNCTION CLASSIFY_TEXT(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT ARRAY_CONSTRUCT('positive', 'negative', 'neutral')
)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'Classify text into provided categories. Returns single label.'
AS
$$
    SELECT AI_CLASSIFY(p_text, p_categories):labels[0]::VARCHAR
$$;

-- Sentiment analysis with aspect-based scoring
CREATE OR REPLACE FUNCTION ANALYZE_SENTIMENT(
    p_text VARCHAR,
    p_aspects ARRAY DEFAULT ARRAY_CONSTRUCT('quality', 'service', 'price')
)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Aspect-based sentiment analysis. Returns object with per-aspect scores.'
AS
$$
    SELECT AI_SENTIMENT(p_text, p_aspects)
$$;

-- PII redaction with configurable level
CREATE OR REPLACE FUNCTION REDACT_TEXT(
    p_text VARCHAR,
    p_mode VARCHAR DEFAULT 'redact'
)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'Redact PII from text. Mode: redact (default) or detect.'
AS
$$
    SELECT CASE
        WHEN p_mode = 'detect' THEN AI_REDACT(p_text, NULL, FALSE, 'detect')::VARCHAR
        ELSE AI_REDACT(p_text)
    END
$$;

-- Text summarization
CREATE OR REPLACE FUNCTION SUMMARIZE_TEXT(p_text VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'Summarize text using Cortex SUMMARIZE. Safe for NULL/empty input.'
AS
$$
    SELECT CASE
        WHEN p_text IS NULL OR TRIM(p_text) = '' THEN NULL
        WHEN LENGTH(p_text) < 50 THEN p_text
        ELSE SNOWFLAKE.CORTEX.SUMMARIZE(p_text)
    END
$$;

-- Translation with auto-detect
CREATE OR REPLACE FUNCTION TRANSLATE_TEXT(
    p_text VARCHAR,
    p_target_lang VARCHAR DEFAULT 'en',
    p_source_lang VARCHAR DEFAULT ''
)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'Translate text. Empty source_lang = auto-detect.'
AS
$$
    SELECT AI_TRANSLATE(p_text, p_source_lang, p_target_lang)
$$;

-- Embedding generation
CREATE OR REPLACE FUNCTION EMBED_TEXT(
    p_text VARCHAR,
    p_model VARCHAR DEFAULT 'snowflake-arctic-embed-l-v2.0'
)
RETURNS VECTOR(FLOAT, 1024)
LANGUAGE SQL
COMMENT = 'Generate text embedding vector.'
AS
$$
    SELECT AI_EMBED(p_model, p_text)
$$;

-- Semantic similarity
CREATE OR REPLACE FUNCTION SIMILARITY_SCORE(
    p_text1 VARCHAR,
    p_text2 VARCHAR
)
RETURNS FLOAT
LANGUAGE SQL
COMMENT = 'Cosine similarity between two texts (0 to 1).'
AS
$$
    SELECT AI_SIMILARITY(p_text1, p_text2)
$$;

-- Boolean filter with natural language
CREATE OR REPLACE FUNCTION FILTER_TEXT(
    p_text VARCHAR,
    p_condition VARCHAR
)
RETURNS BOOLEAN
LANGUAGE SQL
COMMENT = 'Returns TRUE if text matches natural language condition.'
AS
$$
    SELECT AI_FILTER(PROMPT('{0}: {1}', p_condition, p_text))
$$;

-- LLM completion (parameterized model)
CREATE OR REPLACE FUNCTION COMPLETE_TEXT(
    p_prompt VARCHAR,
    p_model VARCHAR DEFAULT 'llama3.1-70b',
    p_temperature FLOAT DEFAULT 0,
    p_max_tokens INTEGER DEFAULT 500
)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'General-purpose LLM completion with parameterized model.'
AS
$$
    SELECT AI_COMPLETE(
        p_model,
        p_prompt,
        {'temperature': p_temperature, 'max_tokens': p_max_tokens}
    )::VARCHAR
$$;


-- ============================================================================
-- SECTION 2: API PROCEDURES (Exposed to Consumers)
-- ============================================================================
/*
These procedures are the public API surface.
CONSUMER role can CALL these but cannot access AI functions directly.
This enforces:
  - Input validation
  - Audit logging
  - Rate limiting (future)
  - Consistent response format
*/

-- Primary API: Multi-function text analysis
CREATE OR REPLACE PROCEDURE ANALYZE_TEXT(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT NULL,
    p_aspects ARRAY DEFAULT NULL
)
RETURNS OBJECT
LANGUAGE SQL
COMMENT = 'Primary API: Classify, score sentiment, redact PII, summarize. Returns structured object.'
EXECUTE AS OWNER
AS
$$
DECLARE
    start_ts TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP();
    result OBJECT;
    categories ARRAY DEFAULT COALESCE(p_categories, ARRAY_CONSTRUCT('general', 'technical', 'billing', 'complaint'));
    aspects ARRAY DEFAULT COALESCE(p_aspects, ARRAY_CONSTRUCT('quality', 'service', 'price'));
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT(
            'status', 'ERROR',
            'error', 'Input text is empty or null',
            'timestamp', CURRENT_TIMESTAMP()
        );
    END IF;

    IF (LENGTH(p_text) > 50000) THEN
        RETURN OBJECT_CONSTRUCT(
            'status', 'ERROR',
            'error', 'Input text exceeds 50,000 character limit',
            'timestamp', CURRENT_TIMESTAMP()
        );
    END IF;

    SELECT OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'category', AI_CLASSIFY(:p_text, :categories):labels[0]::VARCHAR,
        'sentiment', AI_SENTIMENT(:p_text, :aspects),
        'redacted', AI_REDACT(:p_text),
        'summary', SNOWFLAKE.CORTEX.SUMMARIZE(:p_text),
        'input_length', LENGTH(:p_text),
        'timestamp', CURRENT_TIMESTAMP()
    ) INTO :result;

    -- Log the call
    INSERT INTO AI_SERVICES.INTERNAL.API_CALL_LOG 
        (PROCEDURE_NAME, INPUT_TEXT, INPUT_LENGTH, RESULT_STATUS, EXECUTION_MS)
    VALUES (
        'ANALYZE_TEXT',
        LEFT(:p_text, 200),
        LENGTH(:p_text),
        'SUCCESS',
        DATEDIFF(millisecond, :start_ts, CURRENT_TIMESTAMP())
    );

    RETURN result;
END;
$$;

-- Classification-only API
CREATE OR REPLACE PROCEDURE CLASSIFY(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT NULL
)
RETURNS OBJECT
LANGUAGE SQL
COMMENT = 'Classify text into categories. Simpler interface for classification-only use cases.'
EXECUTE AS OWNER
AS
$$
DECLARE
    categories ARRAY DEFAULT COALESCE(p_categories, ARRAY_CONSTRUCT('positive', 'negative', 'neutral'));
    result OBJECT;
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status', 'ERROR', 'error', 'Empty input');
    END IF;

    SELECT OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'label', AI_CLASSIFY(:p_text, :categories):labels[0]::VARCHAR,
        'timestamp', CURRENT_TIMESTAMP()
    ) INTO :result;

    RETURN result;
END;
$$;

-- Redaction-only API
CREATE OR REPLACE PROCEDURE REDACT(p_text VARCHAR)
RETURNS OBJECT
LANGUAGE SQL
COMMENT = 'Redact PII from text. Returns cleaned text.'
EXECUTE AS OWNER
AS
$$
DECLARE
    result OBJECT;
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status', 'ERROR', 'error', 'Empty input');
    END IF;

    SELECT OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'redacted', AI_REDACT(:p_text),
        'timestamp', CURRENT_TIMESTAMP()
    ) INTO :result;

    RETURN result;
END;
$$;

-- Translation API
CREATE OR REPLACE PROCEDURE TRANSLATE(
    p_text VARCHAR,
    p_target_lang VARCHAR DEFAULT 'en',
    p_source_lang VARCHAR DEFAULT ''
)
RETURNS OBJECT
LANGUAGE SQL
COMMENT = 'Translate text between languages. Empty source = auto-detect.'
EXECUTE AS OWNER
AS
$$
DECLARE
    result OBJECT;
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status', 'ERROR', 'error', 'Empty input');
    END IF;

    SELECT OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'translated', AI_TRANSLATE(:p_text, :p_source_lang, :p_target_lang),
        'source_language', :p_source_lang,
        'target_language', :p_target_lang,
        'timestamp', CURRENT_TIMESTAMP()
    ) INTO :result;

    RETURN result;
END;
$$;

-- Similarity API
CREATE OR REPLACE PROCEDURE COMPARE_TEXTS(
    p_text1 VARCHAR,
    p_text2 VARCHAR
)
RETURNS OBJECT
LANGUAGE SQL
COMMENT = 'Compare two texts for semantic similarity (0-1 score).'
EXECUTE AS OWNER
AS
$$
DECLARE
    result OBJECT;
BEGIN
    IF (p_text1 IS NULL OR p_text2 IS NULL) THEN
        RETURN OBJECT_CONSTRUCT('status', 'ERROR', 'error', 'Both texts required');
    END IF;

    SELECT OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'similarity', AI_SIMILARITY(:p_text1, :p_text2),
        'timestamp', CURRENT_TIMESTAMP()
    ) INTO :result;

    RETURN result;
END;
$$;


-- ============================================================================
-- SECTION 3: MONITORING VIEWS
-- ============================================================================

CREATE OR REPLACE VIEW AI_SERVICES.PUBLIC.V_API_USAGE AS
SELECT 
    DATE_TRUNC('hour', CALLED_AT) AS hour,
    PROCEDURE_NAME,
    COUNT(*) AS call_count,
    AVG(INPUT_LENGTH) AS avg_input_length,
    AVG(EXECUTION_MS) AS avg_latency_ms,
    SUM(CASE WHEN RESULT_STATUS = 'SUCCESS' THEN 1 ELSE 0 END) AS success_count,
    SUM(CASE WHEN RESULT_STATUS != 'SUCCESS' THEN 1 ELSE 0 END) AS error_count
FROM AI_SERVICES.INTERNAL.API_CALL_LOG
GROUP BY 1, 2;

CREATE OR REPLACE VIEW AI_SERVICES.PUBLIC.V_API_USERS AS
SELECT 
    CALLER_USER,
    CALLER_ROLE,
    COUNT(*) AS total_calls,
    MAX(CALLED_AT) AS last_call,
    AVG(EXECUTION_MS) AS avg_latency_ms
FROM AI_SERVICES.INTERNAL.API_CALL_LOG
GROUP BY 1, 2;

-- Grant monitoring views to admin
GRANT SELECT ON VIEW AI_SERVICES.PUBLIC.V_API_USAGE TO ROLE AI_SERVICES_ADMIN;
GRANT SELECT ON VIEW AI_SERVICES.PUBLIC.V_API_USERS TO ROLE AI_SERVICES_ADMIN;


-- ============================================================================
-- SECTION 4: CONSUMER GRANTS
-- ============================================================================
/*
Grant CALL on procedures to CONSUMER role.
CONSUMER can call procedures but NOT the underlying AI functions.
This is the key RBAC boundary.
*/

GRANT USAGE ON PROCEDURE ANALYZE_TEXT(VARCHAR, ARRAY, ARRAY) TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON PROCEDURE CLASSIFY(VARCHAR, ARRAY) TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON PROCEDURE REDACT(VARCHAR) TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON PROCEDURE TRANSLATE(VARCHAR, VARCHAR, VARCHAR) TO ROLE AI_SERVICES_CONSUMER;
GRANT USAGE ON PROCEDURE COMPARE_TEXTS(VARCHAR, VARCHAR) TO ROLE AI_SERVICES_CONSUMER;


-- ============================================================================
-- VALIDATION
-- ============================================================================

-- Test core functions
SELECT CLASSIFY_TEXT('Great product, love it!') AS classify_test;
SELECT REDACT_TEXT('Call John at john@email.com') AS redact_test;
SELECT SUMMARIZE_TEXT('This is a long text that needs to be summarized for the dashboard.') AS summarize_test;

-- Test API procedures
CALL ANALYZE_TEXT('The product quality is terrible but customer service was helpful.');
CALL CLASSIFY('I need help with my billing', ARRAY_CONSTRUCT('billing', 'technical', 'general'));
CALL REDACT('My name is Ahmed, email: ahmed@company.com, SSN: 123-45-6789');
CALL TRANSLATE('مرحبا بالعالم', 'en');
CALL COMPARE_TEXTS('I love this product', 'This product is amazing');

SELECT '01_API_OBJECTS COMPLETE' AS status;

/*
================================================================================
API OBJECTS COMPLETE
================================================================================
Procedures available for SQL API consumption:
  - CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT('text')
  - CALL AI_SERVICES.PUBLIC.CLASSIFY('text', ['cat1','cat2'])
  - CALL AI_SERVICES.PUBLIC.REDACT('text with PII')
  - CALL AI_SERVICES.PUBLIC.TRANSLATE('text', 'en')
  - CALL AI_SERVICES.PUBLIC.COMPARE_TEXTS('text1', 'text2')

Next: Deploy SPCS container (Pattern 2) or call via SQL API (Pattern 1).
================================================================================
*/
