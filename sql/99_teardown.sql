/*
================================================================================
99_TEARDOWN.SQL — Remove all workshop objects
================================================================================
Run as: ACCOUNTADMIN
Connection: snow sql -f sql/99_teardown.sql -c <your-connection>

WARNING: Drops everything created during the workshop. Irreversible.
================================================================================
*/

USE ROLE ACCOUNTADMIN;

-- Drop SPCS objects
DROP SERVICE IF EXISTS AI_FUNCTIONS_LAB.SPCS.AI_API_SERVICE;
DROP COMPUTE POOL IF EXISTS AI_API_POOL;

-- Drop database (cascades all schemas, tables, functions, procedures, views)
DROP DATABASE IF EXISTS AI_FUNCTIONS_LAB;

-- Drop warehouse
DROP WAREHOUSE IF EXISTS AI_LAB_WH;

-- Drop roles
USE ROLE SECURITYADMIN;
DROP ROLE IF EXISTS AI_LAB_CONSUMER;
DROP ROLE IF EXISTS AI_LAB_ADMIN;

SELECT '✓ TEARDOWN COMPLETE — All workshop objects removed.' AS status;
