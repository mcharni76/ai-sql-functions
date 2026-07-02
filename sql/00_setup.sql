/*
================================================================================
00_SETUP.SQL — RBAC + Infrastructure for AI SQL Functions API
================================================================================
Run as: ACCOUNTADMIN (or SECURITYADMIN + SYSADMIN combined)
Connection: snow sql -f sql/00_setup.sql -c <your-admin-connection>

This script creates:
  1. Database + schemas (AI_SERVICES)
  2. Warehouse (sized for API workloads)
  3. Roles (least-privilege RBAC)
  4. Role hierarchy and grants
  5. Image repository (for SPCS)
  6. Compute pool (for SPCS)

Account-agnostic: No hardcoded account names. Uses CURRENT_ACCOUNT().
================================================================================
*/

-- ============================================================================
-- VARIABLES (customize these)
-- ============================================================================
SET db_name = 'AI_SERVICES';
SET wh_name = 'AI_SERVICES_WH';
SET pool_name = 'AI_SERVICES_POOL';
SET repo_name = 'AI_SERVICES_REPO';

-- Role names (follows Snowflake best practices: OBJECT_VERB pattern)
SET role_admin = 'AI_SERVICES_ADMIN';       -- Manages objects, deploys services
SET role_api = 'AI_SERVICES_API';           -- Executes AI functions (service identity)
SET role_consumer = 'AI_SERVICES_CONSUMER'; -- Calls procedures only (external callers)


-- ============================================================================
-- STEP 1: CREATE DATABASE + SCHEMAS
-- ============================================================================
/*
WHY: Isolate AI services in their own database for:
  - Clean RBAC boundaries
  - Independent cost tracking
  - Separate lifecycle from analytics data
*/

USE ROLE SYSADMIN;

CREATE DATABASE IF NOT EXISTS IDENTIFIER($db_name)
    COMMENT = 'AI SQL Functions exposed as APIs. See: github.com/mcharni76/ai-sql-functions';

CREATE SCHEMA IF NOT EXISTS IDENTIFIER($db_name || '.PUBLIC')
    COMMENT = 'API procedures and functions';

CREATE SCHEMA IF NOT EXISTS IDENTIFIER($db_name || '.INTERNAL')
    COMMENT = 'Internal objects (stages, image repo, logs)';


-- ============================================================================
-- STEP 2: CREATE WAREHOUSE
-- ============================================================================
/*
WHY: Dedicated warehouse for AI workloads allows:
  - Cost tracking isolation
  - Auto-suspend when idle (cost savings)
  - Separate scaling from analytics workloads

NOTE: XSMALL is sufficient. AI functions are serverless (warehouse only
      parses SQL, not runs the model). Larger warehouse does NOT speed up AI.
*/

CREATE WAREHOUSE IF NOT EXISTS IDENTIFIER($wh_name)
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Dedicated warehouse for AI Services API calls';


-- ============================================================================
-- STEP 3: CREATE ROLES (Least Privilege)
-- ============================================================================
/*
RBAC MODEL:
                    ACCOUNTADMIN
                         |
                    SYSADMIN
                         |
                 AI_SERVICES_ADMIN
                    /          \
         AI_SERVICES_API    AI_SERVICES_CONSUMER
                |
        SNOWFLAKE.CORTEX_USER (database role)

Separation of duties:
  - ADMIN: Deploy, alter objects, manage services
  - API: Execute AI functions (used by SPCS service identity)
  - CONSUMER: Call stored procedures only (external-facing, no direct AI access)
*/

USE ROLE SECURITYADMIN;

CREATE ROLE IF NOT EXISTS IDENTIFIER($role_admin)
    COMMENT = 'Manages AI_SERVICES objects, deploys SPCS services';

CREATE ROLE IF NOT EXISTS IDENTIFIER($role_api)
    COMMENT = 'Executes AI functions. Used as service role for SPCS containers';

CREATE ROLE IF NOT EXISTS IDENTIFIER($role_consumer)
    COMMENT = 'Calls API procedures only. For external integrations and SQL API callers';


-- ============================================================================
-- STEP 4: ROLE HIERARCHY
-- ============================================================================

-- Admin inherits API + Consumer capabilities
GRANT ROLE IDENTIFIER($role_api) TO ROLE IDENTIFIER($role_admin);
GRANT ROLE IDENTIFIER($role_consumer) TO ROLE IDENTIFIER($role_admin);

-- Admin reports to SYSADMIN (standard Snowflake pattern)
GRANT ROLE IDENTIFIER($role_admin) TO ROLE SYSADMIN;

-- Grant admin role to current user for immediate use
GRANT ROLE IDENTIFIER($role_admin) TO USER CURRENT_USER();


-- ============================================================================
-- STEP 5: DATABASE GRANTS
-- ============================================================================

USE ROLE SECURITYADMIN;

-- ADMIN: Full control over AI_SERVICES database
GRANT USAGE ON DATABASE IDENTIFIER($db_name) TO ROLE IDENTIFIER($role_admin);
GRANT ALL PRIVILEGES ON SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_admin);
GRANT ALL PRIVILEGES ON SCHEMA IDENTIFIER($db_name || '.INTERNAL') TO ROLE IDENTIFIER($role_admin);
GRANT CREATE SCHEMA ON DATABASE IDENTIFIER($db_name) TO ROLE IDENTIFIER($role_admin);

-- API: Usage + execute on PUBLIC schema (no DDL)
GRANT USAGE ON DATABASE IDENTIFIER($db_name) TO ROLE IDENTIFIER($role_api);
GRANT USAGE ON SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_api);
GRANT USAGE ON ALL FUNCTIONS IN SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_api);
GRANT USAGE ON ALL PROCEDURES IN SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_api);
GRANT USAGE ON FUTURE FUNCTIONS IN SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_api);
GRANT USAGE ON FUTURE PROCEDURES IN SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_api);

-- CONSUMER: Only USAGE + CALL on procedures (no functions, no direct AI access)
GRANT USAGE ON DATABASE IDENTIFIER($db_name) TO ROLE IDENTIFIER($role_consumer);
GRANT USAGE ON SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_consumer);
GRANT USAGE ON ALL PROCEDURES IN SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_consumer);
GRANT USAGE ON FUTURE PROCEDURES IN SCHEMA IDENTIFIER($db_name || '.PUBLIC') TO ROLE IDENTIFIER($role_consumer);


-- ============================================================================
-- STEP 6: WAREHOUSE GRANTS
-- ============================================================================

GRANT USAGE ON WAREHOUSE IDENTIFIER($wh_name) TO ROLE IDENTIFIER($role_admin);
GRANT USAGE ON WAREHOUSE IDENTIFIER($wh_name) TO ROLE IDENTIFIER($role_api);
GRANT USAGE ON WAREHOUSE IDENTIFIER($wh_name) TO ROLE IDENTIFIER($role_consumer);


-- ============================================================================
-- STEP 7: CORTEX AI FUNCTION ACCESS
-- ============================================================================
/*
WHY: AI SQL functions require the SNOWFLAKE.CORTEX_USER database role.
     Without this, any AI function call returns a permission error.

     We grant to API role (which ADMIN inherits).
     CONSUMER does NOT get this directly — they call procedures that internally use AI.
*/

GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE IDENTIFIER($role_api);


-- ============================================================================
-- STEP 8: CROSS-REGION INFERENCE (Optional but Recommended)
-- ============================================================================
/*
WHY: Not all models are available in all regions.
     Cross-region inference routes requests to the nearest available region.
     Without this, some AI_COMPLETE model calls may fail.

IMPORTANT: This is an ACCOUNT-LEVEL setting. Requires ACCOUNTADMIN.
*/

USE ROLE ACCOUNTADMIN;
ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';


-- ============================================================================
-- STEP 9: IMAGE REPOSITORY (for SPCS deployment)
-- ============================================================================
/*
WHY: SPCS containers need an image repository to store Docker images.
     This is created in the INTERNAL schema (not exposed to consumers).
*/

USE ROLE IDENTIFIER($role_admin);
USE DATABASE IDENTIFIER($db_name);
USE SCHEMA INTERNAL;

CREATE IMAGE REPOSITORY IF NOT EXISTS IDENTIFIER($repo_name)
    COMMENT = 'Docker images for AI Services SPCS containers';


-- ============================================================================
-- STEP 10: COMPUTE POOL (for SPCS deployment)
-- ============================================================================
/*
WHY: SPCS services need a compute pool to run containers.
     CPU_X64_XS is sufficient since AI functions are serverless
     (the container only orchestrates, doesn't do heavy compute).

NOTE: Requires ACCOUNTADMIN or SYSADMIN with CREATE COMPUTE POOL privilege.
*/

USE ROLE SYSADMIN;

CREATE COMPUTE POOL IF NOT EXISTS IDENTIFIER($pool_name)
    MIN_NODES = 1
    MAX_NODES = 2
    INSTANCE_FAMILY = CPU_X64_XS
    AUTO_SUSPEND_SECS = 300
    AUTO_RESUME = TRUE
    COMMENT = 'Compute pool for AI Services API containers';

GRANT USAGE ON COMPUTE POOL IDENTIFIER($pool_name) TO ROLE IDENTIFIER($role_admin);
GRANT MONITOR ON COMPUTE POOL IDENTIFIER($pool_name) TO ROLE IDENTIFIER($role_admin);


-- ============================================================================
-- STEP 11: LOGGING TABLE
-- ============================================================================
/*
WHY: Track all API calls for audit, cost analysis, and debugging.
*/

USE ROLE IDENTIFIER($role_admin);
USE DATABASE IDENTIFIER($db_name);
USE SCHEMA INTERNAL;

CREATE TABLE IF NOT EXISTS API_CALL_LOG (
    CALL_ID VARCHAR DEFAULT UUID_STRING(),
    CALLED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    PROCEDURE_NAME VARCHAR,
    INPUT_TEXT VARCHAR,
    INPUT_LENGTH INTEGER,
    RESULT_STATUS VARCHAR,
    EXECUTION_MS INTEGER,
    CALLER_ROLE VARCHAR DEFAULT CURRENT_ROLE(),
    CALLER_USER VARCHAR DEFAULT CURRENT_USER(),
    CALLER_IP VARCHAR DEFAULT CURRENT_IP_ADDRESS()
);

GRANT INSERT ON TABLE IDENTIFIER($db_name || '.INTERNAL.API_CALL_LOG') TO ROLE IDENTIFIER($role_api);
GRANT SELECT ON TABLE IDENTIFIER($db_name || '.INTERNAL.API_CALL_LOG') TO ROLE IDENTIFIER($role_admin);


-- ============================================================================
-- VALIDATION
-- ============================================================================

USE ROLE IDENTIFIER($role_admin);
USE DATABASE IDENTIFIER($db_name);
USE WAREHOUSE IDENTIFIER($wh_name);

SELECT 
    'SETUP COMPLETE' AS status,
    CURRENT_ACCOUNT() AS account,
    CURRENT_DATABASE() AS database,
    CURRENT_WAREHOUSE() AS warehouse,
    CURRENT_ROLE() AS role;

-- Verify AI functions are accessible
SELECT AI_CLASSIFY('test', ['positive', 'negative']) AS ai_test;

/*
================================================================================
SETUP COMPLETE
================================================================================
Next: Run sql/01_api_objects.sql to create API procedures and functions.
================================================================================
*/
