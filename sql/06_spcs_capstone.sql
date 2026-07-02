/*
================================================================================
LAB 06: SPCS CAPSTONE — Container REST API
================================================================================
SNOWPARK CONTAINER SERVICES | FastAPI | PUBLIC ENDPOINTS | SERVICE FUNCTIONS

Duration: 30 minutes (or read-only if Docker unavailable)
Run as: AI_LAB_ADMIN
Requires: Docker (for build/push), SPCS-enabled account

LEARNING OBJECTIVES:
1. Deploy a FastAPI container to Snowpark Container Services
2. Expose AI functions as REST endpoints with OpenAPI docs
3. Create service functions callable from SQL
4. Understand when SPCS > SQL API

WHEN TO USE SPCS OVER SQL API:
┌─────────────────────┬─────────────────────────────────────────────────────┐
│ SQL API (Lab 05)    │ SPCS Container (this lab)                           │
├─────────────────────┼─────────────────────────────────────────────────────┤
│ 500ms-2s latency    │ 100-500ms latency                                  │
│ No custom logic     │ Full Python/business logic                          │
│ No OpenAPI docs     │ Auto-generated Swagger UI                           │
│ Snowflake auth only │ Custom auth + Snowflake auth                        │
│ Simple setup        │ Docker + compute pool required                      │
│ Good for: internal  │ Good for: external-facing, partner APIs             │
└─────────────────────┴─────────────────────────────────────────────────────┘
================================================================================
*/

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;


-- ============================================================================
-- STEP 1: CREATE IMAGE REPOSITORY
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS AI_FUNCTIONS_LAB.SPCS;

USE SCHEMA AI_FUNCTIONS_LAB.SPCS;

CREATE IMAGE REPOSITORY IF NOT EXISTS AI_API_REPO
    COMMENT = 'Docker images for AI API containers';

-- Get the repository URL (needed for docker push)
SHOW IMAGE REPOSITORIES IN SCHEMA AI_FUNCTIONS_LAB.SPCS;
-- Copy the repository_url value for Step 3


-- ============================================================================
-- STEP 2: CREATE COMPUTE POOL
-- ============================================================================
/*
CPU_X64_XS is sufficient — the container only orchestrates.
AI functions are serverless (Snowflake runs the models, not your container).
*/

USE ROLE SYSADMIN;

CREATE COMPUTE POOL IF NOT EXISTS AI_API_POOL
    MIN_NODES = 1
    MAX_NODES = 2
    INSTANCE_FAMILY = CPU_X64_XS
    AUTO_SUSPEND_SECS = 300
    AUTO_RESUME = TRUE
    COMMENT = 'Container pool for AI API service';

GRANT USAGE ON COMPUTE POOL AI_API_POOL TO ROLE AI_LAB_ADMIN;

USE ROLE AI_LAB_ADMIN;


-- ============================================================================
-- STEP 3: BUILD & PUSH DOCKER IMAGE
-- ============================================================================
/*
Run these commands in your terminal (not in Snowflake):

  # Navigate to project
  cd ai-sql-functions/

  # Build
  docker build -t ai-api:latest ./spcs/

  # Login to Snowflake registry
  snow spcs image-registry login -c <your-connection>

  # Tag (replace with YOUR repository_url from Step 1)
  docker tag ai-api:latest <repository_url>/ai_api:latest

  # Push
  docker push <repository_url>/ai_api:latest

The FastAPI app (spcs/app.py) exposes:
  GET  /health        → Health check
  POST /v1/analyze    → Full analysis
  POST /v1/classify   → Classification
  POST /v1/redact     → PII redaction
  POST /v1/translate  → Translation
  POST /v1/similarity → Semantic similarity
  POST /v1/embed      → Vector embedding
*/


-- ============================================================================
-- STEP 4: CREATE THE SERVICE
-- ============================================================================

USE SCHEMA AI_FUNCTIONS_LAB.SPCS;

CREATE SERVICE IF NOT EXISTS AI_API_SERVICE
    IN COMPUTE POOL AI_API_POOL
    FROM SPECIFICATION $$
spec:
  containers:
  - name: api
    image: /ai_functions_lab/spcs/ai_api_repo/ai_api:latest
    env:
      SNOWFLAKE_WAREHOUSE: AI_LAB_WH
      SNOWFLAKE_DATABASE: AI_FUNCTIONS_LAB
      SNOWFLAKE_SCHEMA: LAB
    readinessProbe:
      port: 8080
      path: /health
  endpoints:
  - name: api
    port: 8080
    public: true
$$
COMMENT = 'AI SQL Functions exposed as REST API';

-- Check service status (wait 1-2 min)
SELECT SYSTEM$GET_SERVICE_STATUS('AI_FUNCTIONS_LAB.SPCS.AI_API_SERVICE');

-- Get the public endpoint URL
SHOW ENDPOINTS IN SERVICE AI_FUNCTIONS_LAB.SPCS.AI_API_SERVICE;


-- ============================================================================
-- STEP 5: TEST THE REST API
-- ============================================================================
/*
Once the endpoint is ready, test from terminal:

  ENDPOINT="https://<ingress-url-from-step-4>"

  # Health check
  curl "$ENDPOINT/health"

  # Classify
  curl -X POST "$ENDPOINT/v1/classify" \
    -H "Content-Type: application/json" \
    -d '{"text": "I need a refund", "categories": ["billing","technical","general"]}'

  # Full analysis
  curl -X POST "$ENDPOINT/v1/analyze" \
    -H "Content-Type: application/json" \
    -d '{"text": "Ahmed (ahmed@co.com) says quality is terrible but price is good"}'

  # OpenAPI docs (Swagger UI)
  open "$ENDPOINT/docs"
*/


-- ============================================================================
-- STEP 6: SERVICE FUNCTIONS (SQL ↔ REST bridge)
-- ============================================================================
/*
Service functions let you call SPCS endpoints FROM SQL.
This bridges: SQL callers → container → AI functions → response
*/

CREATE FUNCTION IF NOT EXISTS CLASSIFY_VIA_API(text VARCHAR)
    RETURNS VARCHAR
    SERVICE = AI_FUNCTIONS_LAB.SPCS.AI_API_SERVICE
    ENDPOINT = api
    AS '/v1/classify';

-- Now SQL users can call the container API:
-- SELECT CLASSIFY_VIA_API('I need billing help') AS result;


-- ============================================================================
-- WORKSHOP COMPLETE
-- ============================================================================
/*
================================================================================
CONGRATULATIONS — FULL JOURNEY COMPLETE
================================================================================

Lab 00: Setup (RBAC, database, sample data)
Lab 01: Text Intelligence (5 functions: COMPLETE, CLASSIFY, FILTER, SENTIMENT, REDACT)
Lab 02: Document Intelligence (4 functions: EXTRACT, PARSE_DOCUMENT, TRANSCRIBE, TRANSLATE)
Lab 03: Embeddings & Search (5 functions: EMBED, SIMILARITY, SUMMARIZE, AGG, SUMMARIZE_AGG)
Lab 04: Production Patterns (convenience functions, pipelines, governance, cost)
Lab 05: API Exposure (stored procedures + SQL API + RBAC boundary)
Lab 06: SPCS Capstone (FastAPI container + REST endpoints + service functions)

WHAT YOU BUILT:
  - 14 AI functions mastered
  - Production enrichment pipeline (translate → classify → score → redact → store)
  - Governance layer (safe views, audit logs, cost tracking)
  - REST API accessible by any HTTP client (mobile app, partner, IoT)
  - Role-based security (ADMIN vs CONSUMER boundary)

TRADITIONAL APPROACH: 6-8 weeks, 4 services, 3 engineers, ongoing maintenance
THIS APPROACH: One afternoon, one person, zero infrastructure

================================================================================
TEARDOWN: Run sql/99_teardown.sql to remove everything
================================================================================
*/
