/*
================================================================================
99_TEARDOWN.SQL — Clean removal of all AI Services objects
================================================================================
Run as: ACCOUNTADMIN
Connection: snow sql -f sql/99_teardown.sql -c <your-admin-connection>

WARNING: This drops ALL objects created by 00_setup.sql and 01_api_objects.sql.
         This is irreversible.
================================================================================
*/

USE ROLE ACCOUNTADMIN;

-- Drop service (if SPCS was deployed)
DROP SERVICE IF EXISTS AI_SERVICES.INTERNAL.AI_API_SERVICE;

-- Drop compute pool
DROP COMPUTE POOL IF EXISTS AI_SERVICES_POOL;

-- Drop database (cascades all schemas, tables, functions, procedures)
DROP DATABASE IF EXISTS AI_SERVICES;

-- Drop warehouse
DROP WAREHOUSE IF EXISTS AI_SERVICES_WH;

-- Drop roles (must revoke from SYSADMIN first)
USE ROLE SECURITYADMIN;
REVOKE ROLE AI_SERVICES_ADMIN FROM ROLE SYSADMIN;
DROP ROLE IF EXISTS AI_SERVICES_CONSUMER;
DROP ROLE IF EXISTS AI_SERVICES_API;
DROP ROLE IF EXISTS AI_SERVICES_ADMIN;

-- Reset cross-region (optional, comment out if you want to keep it)
-- USE ROLE ACCOUNTADMIN;
-- ALTER ACCOUNT UNSET CORTEX_ENABLED_CROSS_REGION;

SELECT 'TEARDOWN COMPLETE — All AI_SERVICES objects removed.' AS status;
