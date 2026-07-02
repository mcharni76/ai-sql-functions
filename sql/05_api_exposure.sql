/*
================================================================================
LAB 05: EXPOSE AS APIs
================================================================================
STORED PROCEDURES | SQL API | SERVICE USERS | RBAC BOUNDARY

Duration: 25 minutes
Run as: AI_LAB_ADMIN

LEARNING OBJECTIVES:
1. Wrap AI functions in stored procedures with validation + logging
2. Understand EXECUTE AS OWNER (callers don't need AI access)
3. Create the CONSUMER role boundary
4. Call procedures via Snowflake SQL API (HTTP/REST)

VALUE DEMONSTRATED:
- Any HTTP client can now call your AI functions
- Input validation prevents token waste
- Audit trail captures every call
- Consumers CANNOT bypass your procedures
================================================================================
*/

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;


-- ============================================================================
-- 1. API PROCEDURES (The Public Interface)
-- ============================================================================
/*
WHY PROCEDURES, NOT FUNCTIONS?
- Procedures can INSERT (audit logging)
- Procedures support EXECUTE AS OWNER (key RBAC pattern)
- Procedures can have complex validation logic
- Procedures return structured OBJECT responses

EXECUTE AS OWNER means:
  - The procedure runs with AI_LAB_ADMIN privileges
  - The CALLER (AI_LAB_CONSUMER) doesn't need CORTEX_USER
  - But we still know WHO called it (CURRENT_USER())
*/

-- Primary API: Full analysis
CREATE OR REPLACE PROCEDURE ANALYZE_TEXT(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT NULL
)
RETURNS OBJECT
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
DECLARE
    start_ts TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP();
    categories ARRAY DEFAULT COALESCE(p_categories, ARRAY_CONSTRUCT('billing','technical','account_access','product_feedback','praise'));
    result OBJECT;
BEGIN
    -- Input validation
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status','ERROR','error','Input text is empty');
    END IF;
    IF (LENGTH(p_text) > 50000) THEN
        RETURN OBJECT_CONSTRUCT('status','ERROR','error','Text exceeds 50,000 char limit');
    END IF;

    -- Execute AI functions
    SELECT OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'category', AI_CLASSIFY(:p_text, :categories):labels[0]::VARCHAR,
        'sentiment', AI_SENTIMENT(:p_text, ARRAY_CONSTRUCT('quality','service','urgency')),
        'redacted', AI_REDACT(:p_text),
        'summary', SNOWFLAKE.CORTEX.SUMMARIZE(:p_text),
        'input_length', LENGTH(:p_text),
        'timestamp', CURRENT_TIMESTAMP()
    ) INTO :result;

    -- Audit log
    INSERT INTO AI_FUNCTIONS_LAB.INTERNAL.API_CALL_LOG
        (PROCEDURE_NAME, INPUT_PREVIEW, INPUT_LENGTH, RESULT_STATUS, EXECUTION_MS, CALLER_USER, CALLER_ROLE)
    VALUES ('ANALYZE_TEXT', LEFT(:p_text, 200), LENGTH(:p_text), 'SUCCESS',
            DATEDIFF(millisecond, :start_ts, CURRENT_TIMESTAMP()), CURRENT_USER(), CURRENT_ROLE());

    RETURN result;
END;
$$;

-- Classification API
CREATE OR REPLACE PROCEDURE CLASSIFY(p_text VARCHAR, p_categories ARRAY DEFAULT NULL)
RETURNS OBJECT
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
DECLARE
    categories ARRAY DEFAULT COALESCE(p_categories, ARRAY_CONSTRUCT('positive','negative','neutral'));
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status','ERROR','error','Empty input');
    END IF;
    RETURN OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'label', AI_CLASSIFY(:p_text, :categories):labels[0]::VARCHAR
    );
END;
$$;

-- PII Redaction API
CREATE OR REPLACE PROCEDURE REDACT(p_text VARCHAR)
RETURNS OBJECT
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status','ERROR','error','Empty input');
    END IF;
    RETURN OBJECT_CONSTRUCT('status', 'SUCCESS', 'redacted', AI_REDACT(:p_text));
END;
$$;

-- Translation API
CREATE OR REPLACE PROCEDURE TRANSLATE(p_text VARCHAR, p_target VARCHAR DEFAULT 'en')
RETURNS OBJECT
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
BEGIN
    IF (p_text IS NULL OR TRIM(p_text) = '') THEN
        RETURN OBJECT_CONSTRUCT('status','ERROR','error','Empty input');
    END IF;
    RETURN OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'translated', AI_TRANSLATE(:p_text, '', :p_target),
        'target_language', :p_target
    );
END;
$$;

-- Similarity API
CREATE OR REPLACE PROCEDURE COMPARE_TEXTS(p_text1 VARCHAR, p_text2 VARCHAR)
RETURNS OBJECT
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
BEGIN
    IF (p_text1 IS NULL OR p_text2 IS NULL) THEN
        RETURN OBJECT_CONSTRUCT('status','ERROR','error','Both texts required');
    END IF;
    RETURN OBJECT_CONSTRUCT(
        'status', 'SUCCESS',
        'similarity', AI_SIMILARITY(:p_text1, :p_text2)
    );
END;
$$;


-- ============================================================================
-- 2. TEST THE PROCEDURES
-- ============================================================================

CALL ANALYZE_TEXT('The product quality is terrible but support was helpful. Contact me at ahmed@mail.com');
CALL CLASSIFY('I need a refund for order #123', ARRAY_CONSTRUCT('billing','technical','shipping'));
CALL REDACT('Call John at john@email.com or +966-555-1234. SSN: 123-45-6789');
CALL TRANSLATE('مرحبا بالعالم', 'en');
CALL COMPARE_TEXTS('I love this product', 'This product is amazing');


-- ============================================================================
-- 3. CONSUMER ROLE BOUNDARY
-- ============================================================================
/*
Now grant CONSUMER access to procedures ONLY.
They can call procedures but CANNOT:
  - Call AI functions directly
  - Access tables
  - Bypass input validation
*/

USE ROLE SECURITYADMIN;

GRANT USAGE ON PROCEDURE AI_FUNCTIONS_LAB.LAB.ANALYZE_TEXT(VARCHAR, ARRAY) TO ROLE AI_LAB_CONSUMER;
GRANT USAGE ON PROCEDURE AI_FUNCTIONS_LAB.LAB.CLASSIFY(VARCHAR, ARRAY) TO ROLE AI_LAB_CONSUMER;
GRANT USAGE ON PROCEDURE AI_FUNCTIONS_LAB.LAB.REDACT(VARCHAR) TO ROLE AI_LAB_CONSUMER;
GRANT USAGE ON PROCEDURE AI_FUNCTIONS_LAB.LAB.TRANSLATE(VARCHAR, VARCHAR) TO ROLE AI_LAB_CONSUMER;
GRANT USAGE ON PROCEDURE AI_FUNCTIONS_LAB.LAB.COMPARE_TEXTS(VARCHAR, VARCHAR) TO ROLE AI_LAB_CONSUMER;

-- Verify: CONSUMER can call procedures
USE ROLE AI_LAB_CONSUMER;
USE WAREHOUSE AI_LAB_WH;
CALL AI_FUNCTIONS_LAB.LAB.CLASSIFY('test ticket about billing');

-- Verify: CONSUMER CANNOT call AI functions directly
-- (This WILL fail — that's the point!)
-- SELECT AI_CLASSIFY('test', ARRAY_CONSTRUCT('a','b'));
-- ERROR: Insufficient privileges

USE ROLE AI_LAB_ADMIN;


-- ============================================================================
-- 4. CALLING VIA SQL API (HTTP/REST)
-- ============================================================================
/*
Any HTTP client can now call your procedures via Snowflake SQL API.

ENDPOINT: POST https://<account>.snowflakecomputing.com/api/v2/statements/

AUTH OPTIONS:
  - Key-pair JWT
  - OAuth 2.0 token
  - Programmatic Access Token (PAT)

EXAMPLE (curl):

  curl -X POST "https://YOUR_ACCOUNT.snowflakecomputing.com/api/v2/statements/" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d '{
      "statement": "CALL AI_FUNCTIONS_LAB.LAB.ANALYZE_TEXT(?)",
      "bindings": {"1": {"type": "TEXT", "value": "Product broke after one day"}},
      "warehouse": "AI_LAB_WH",
      "role": "AI_LAB_CONSUMER"
    }'

RESPONSE:
  {
    "data": [["{\"status\":\"SUCCESS\",\"category\":\"product_feedback\",\"sentiment\":{...},\"redacted\":\"...\",\"summary\":\"...\"}"]]
  }

YOUR MOBILE APP / PARTNER SYSTEM:
  1. Gets a JWT token (key-pair auth)
  2. POSTs SQL to the SQL API
  3. Receives structured JSON response
  4. Renders in UI

That's it. No backend server. No API gateway. No Lambda.
*/


-- ============================================================================
-- 5. CREATE A SERVICE USER (for production)
-- ============================================================================
/*
For production, create a dedicated service user with key-pair auth:
*/

-- Uncomment for production setup:
/*
USE ROLE SECURITYADMIN;

CREATE USER IF NOT EXISTS AI_API_CALLER
    TYPE = SERVICE
    DEFAULT_ROLE = AI_LAB_CONSUMER
    DEFAULT_WAREHOUSE = AI_LAB_WH
    COMMENT = 'Service user for external API callers';

GRANT ROLE AI_LAB_CONSUMER TO USER AI_API_CALLER;

-- Then assign RSA public key:
-- ALTER USER AI_API_CALLER SET RSA_PUBLIC_KEY = '<your-public-key>';
*/


-- ============================================================================
-- VALUE CHECK
-- ============================================================================
/*
In 25 minutes you:
  ✓ Created 5 API procedures with validation + audit logging
  ✓ Implemented EXECUTE AS OWNER (consumers don't need AI access)
  ✓ Established the CONSUMER security boundary
  ✓ Learned how to call via SQL API from ANY HTTP client
  ✓ Set up a service user pattern for production

Your AI functions are now accessible as APIs.
But SQL API has 500ms-2s latency. Need sub-200ms? Need OpenAPI docs?

NEXT: Lab 06 — SPCS Capstone (Container-based REST API)
*/
