/*
================================================================================
LAB 00: SETUP
================================================================================
RBAC | DATABASE | WAREHOUSE | SAMPLE DATA | CROSS-REGION

Duration: 10 minutes
Run as: ACCOUNTADMIN
Connection: snow sql -f sql/00_setup.sql -c <your-connection>

WHAT THIS CREATES:
  1. Database: AI_FUNCTIONS_LAB
  2. Schemas: LAB (your workspace), INTERNAL (audit/logs)
  3. Warehouse: AI_LAB_WH (XSMALL, auto-suspend)
  4. Roles: AI_LAB_ADMIN (you), AI_LAB_CONSUMER (API callers)
  5. Sample data: SUPPORT_TICKETS (15 bilingual tickets with PII)
  6. Cross-region inference (all models available)

ACCOUNT-AGNOSTIC: No hardcoded account names. Works on any Snowflake account.
================================================================================
*/


-- ============================================================================
-- STEP 1: RBAC (Roles + Hierarchy)
-- ============================================================================

USE ROLE SECURITYADMIN;

CREATE ROLE IF NOT EXISTS AI_LAB_ADMIN
    COMMENT = 'Workshop participant role. Full access to lab objects.';

CREATE ROLE IF NOT EXISTS AI_LAB_CONSUMER
    COMMENT = 'External API caller role. Procedures only, no direct AI access.';

GRANT ROLE AI_LAB_CONSUMER TO ROLE AI_LAB_ADMIN;
GRANT ROLE AI_LAB_ADMIN TO ROLE SYSADMIN;
GRANT ROLE AI_LAB_ADMIN TO USER CURRENT_USER();


-- ============================================================================
-- STEP 2: DATABASE + SCHEMAS
-- ============================================================================

USE ROLE SYSADMIN;

CREATE DATABASE IF NOT EXISTS AI_FUNCTIONS_LAB
    COMMENT = 'Hands-on workshop: Snowflake Cortex AI SQL Functions → APIs';

CREATE SCHEMA IF NOT EXISTS AI_FUNCTIONS_LAB.LAB
    COMMENT = 'Workshop workspace — all lab objects live here';

CREATE SCHEMA IF NOT EXISTS AI_FUNCTIONS_LAB.INTERNAL
    COMMENT = 'Audit logs and monitoring (not exposed to consumers)';


-- ============================================================================
-- STEP 3: WAREHOUSE
-- ============================================================================

CREATE WAREHOUSE IF NOT EXISTS AI_LAB_WH
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Workshop warehouse. XSMALL is sufficient — AI functions are serverless.';


-- ============================================================================
-- STEP 4: GRANTS
-- ============================================================================

USE ROLE SECURITYADMIN;

-- ADMIN: Full control
GRANT ALL PRIVILEGES ON DATABASE AI_FUNCTIONS_LAB TO ROLE AI_LAB_ADMIN;
GRANT ALL PRIVILEGES ON SCHEMA AI_FUNCTIONS_LAB.LAB TO ROLE AI_LAB_ADMIN;
GRANT ALL PRIVILEGES ON SCHEMA AI_FUNCTIONS_LAB.INTERNAL TO ROLE AI_LAB_ADMIN;
GRANT USAGE ON WAREHOUSE AI_LAB_WH TO ROLE AI_LAB_ADMIN;
GRANT USAGE ON WAREHOUSE AI_LAB_WH TO ROLE AI_LAB_CONSUMER;

-- AI function access (required for Cortex AI)
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE AI_LAB_ADMIN;

-- CONSUMER: Procedures only (granted later in Lab 05)
GRANT USAGE ON DATABASE AI_FUNCTIONS_LAB TO ROLE AI_LAB_CONSUMER;
GRANT USAGE ON SCHEMA AI_FUNCTIONS_LAB.LAB TO ROLE AI_LAB_CONSUMER;


-- ============================================================================
-- STEP 5: CROSS-REGION INFERENCE
-- ============================================================================

USE ROLE ACCOUNTADMIN;
ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';


-- ============================================================================
-- STEP 6: SAMPLE DATA
-- ============================================================================

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;

CREATE OR REPLACE TABLE SUPPORT_TICKETS (
    TICKET_ID VARCHAR(10) PRIMARY KEY,
    CREATED_AT TIMESTAMP_NTZ,
    CUSTOMER_NAME VARCHAR(200),
    CUSTOMER_EMAIL VARCHAR(200),
    CHANNEL VARCHAR(20),
    CATEGORY VARCHAR(50) DEFAULT 'unknown',
    TEXT VARCHAR(2000),
    LANGUAGE VARCHAR(5),
    RATING INTEGER
);

INSERT INTO SUPPORT_TICKETS VALUES
('T001','2026-06-15 09:12:00','Ahmed Al-Rashid','ahmed.rashid@email.com','chat','unknown','The wifi at your lounge was completely unusable. I paid extra for premium access and couldn''t even load email. Very disappointed.','en',1),
('T002','2026-06-15 10:45:00','Sarah Johnson','sarah.j@company.com','email','unknown','Great experience with the onboarding process. The team was very helpful and got us set up in under an hour.','en',5),
('T003','2026-06-15 11:30:00','محمد بن سالم','mohammed.s@hotmail.com','phone','unknown','الخدمة كانت ممتازة والموظفين متعاونين جداً. شكراً لكم','ar',5),
('T004','2026-06-15 14:00:00','Fatima Noor','fatima.n@gmail.com','chat','unknown','I''ve been waiting 3 weeks for my refund. Called twice, emailed once, still nothing. This is unacceptable. My account number is AC-2026-7891.','en',1),
('T005','2026-06-16 08:20:00','John Smith','john.smith@corp.net','email','unknown','The new dashboard feature is okay. Not great, not terrible. Does what it says.','en',3),
('T006','2026-06-16 09:45:00','Khalid Ibrahim','khalid.i@org.sa','chat','unknown','Your security team locked my account because I logged in from a new device. Took 2 hours to resolve. My phone is +966-555-123-4567.','en',2),
('T007','2026-06-16 11:00:00','نورة العتيبي','noura.a@email.com','phone','unknown','المنتج سيء جداً والدعم الفني لا يرد على الاتصالات. أريد استرجاع أموالي فوراً','ar',1),
('T008','2026-06-17 07:30:00','David Chen','david.c@tech.io','email','unknown','Incredible product. The AI features saved our team 40 hours per week. Worth every penny of the enterprise plan.','en',5),
('T009','2026-06-17 10:15:00','Maria Garcia','maria.g@startup.co','chat','unknown','The billing page shows incorrect charges. I''m on the Pro plan but was charged Enterprise rates. Invoice #INV-2026-4521 for reference. My credit card ending 4532 was overcharged.','en',1),
('T010','2026-06-17 13:40:00','Omar Hassan','omar.h@biz.ae','email','unknown','Mixed feelings about the update. The new UI looks modern but it''s slower than before. Some features I used daily are now buried in submenus.','en',3),
('T011','2026-06-18 08:00:00','Lisa Park','lisa.p@enterprise.com','phone','unknown','Our entire team lost access to the platform for 4 hours yesterday. No notification, no status page update. We have an SLA that guarantees 99.9% uptime.','en',1),
('T012','2026-06-18 09:30:00','عبدالله القحطاني','abdullah.q@mail.sa','chat','unknown','أحتاج مساعدة في إعداد التكامل مع نظام SAP. الوثائق غير واضحة بالعربي','ar',3),
('T013','2026-06-18 11:15:00','Emma Wilson','emma.w@agency.uk','email','unknown','Your support agent Rachel was absolutely fantastic. She stayed on the call for 45 minutes until my issue was completely resolved. Please recognize her work.','en',5),
('T014','2026-06-19 07:45:00','Raj Patel','raj.p@fintech.in','chat','unknown','The API rate limits are too restrictive for our use case. We need at least 10K requests per minute but the current plan caps at 1K. Can we discuss enterprise options?','en',3),
('T015','2026-06-19 10:00:00','فهد المالكي','fahd.m@co.sa','email','unknown','واجهت مشكلة في الدفع. بطاقتي الائتمانية رقم 4111-2222-3333-4444 لم تعمل وأحتاج طريقة دفع بديلة','ar',2);


-- ============================================================================
-- STEP 7: AUDIT TABLE
-- ============================================================================

USE SCHEMA INTERNAL;

CREATE TABLE IF NOT EXISTS API_CALL_LOG (
    CALL_ID VARCHAR DEFAULT UUID_STRING(),
    CALLED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    PROCEDURE_NAME VARCHAR,
    INPUT_PREVIEW VARCHAR(200),
    INPUT_LENGTH INTEGER,
    RESULT_STATUS VARCHAR,
    EXECUTION_MS INTEGER,
    CALLER_USER VARCHAR DEFAULT CURRENT_USER(),
    CALLER_ROLE VARCHAR DEFAULT CURRENT_ROLE()
);


-- ============================================================================
-- VALIDATION
-- ============================================================================

USE SCHEMA LAB;

SELECT COUNT(*) AS ticket_count FROM SUPPORT_TICKETS;
-- EXPECTED: 15

SELECT AI_CLASSIFY('test', ARRAY_CONSTRUCT('positive', 'negative')) AS ai_test;
-- EXPECTED: JSON with label (proves AI functions work)

SELECT
    '✓ SETUP COMPLETE' AS status,
    CURRENT_DATABASE() AS database,
    CURRENT_SCHEMA() AS schema,
    CURRENT_ROLE() AS role,
    (SELECT COUNT(*) FROM SUPPORT_TICKETS) AS tickets_loaded;
