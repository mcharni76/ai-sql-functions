/*
================================================================================
LAB 03: EMBEDDINGS, SEARCH & AGGREGATION
================================================================================
AI_EMBED | AI_SIMILARITY | SUMMARIZE | AI_AGG | AI_SUMMARIZE_AGG

Duration: 25 minutes
Run as: AI_LAB_ADMIN

LEARNING OBJECTIVES:
1. Generate embeddings for semantic search (AI_EMBED)
2. Find similar tickets without keyword matching (AI_SIMILARITY)
3. Summarize individual texts (SUMMARIZE)
4. Aggregate insights across rows (AI_AGG, AI_SUMMARIZE_AGG)

VALUE DEMONSTRATED:
- Semantic search without a vector database
- Aggregate intelligence over thousands of rows
- No chunking, no context window management
================================================================================
*/

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;


-- ============================================================================
-- 1. AI_EMBED — Generate vector embeddings
-- ============================================================================

-- Embed a single text
SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', 'billing issue with my subscription');

-- Add embeddings to the tickets table
ALTER TABLE SUPPORT_TICKETS ADD COLUMN IF NOT EXISTS EMBEDDING VECTOR(FLOAT, 1024);

UPDATE SUPPORT_TICKETS
SET EMBEDDING = AI_EMBED('snowflake-arctic-embed-l-v2.0', TEXT)
WHERE LANGUAGE = 'en';

SELECT TICKET_ID, LEFT(TEXT, 50) AS preview, EMBEDDING IS NOT NULL AS has_embedding
FROM SUPPORT_TICKETS WHERE LANGUAGE = 'en';


-- ============================================================================
-- 2. AI_SIMILARITY — Semantic search
-- ============================================================================

-- Find tickets similar to a search query (no keyword matching!)
SELECT 
    TICKET_ID,
    RATING,
    LEFT(TEXT, 80) AS preview,
    AI_SIMILARITY('customer wants a refund', TEXT) AS similarity
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
ORDER BY similarity DESC
LIMIT 5;

-- Find tickets similar to ANOTHER ticket
SELECT 
    t2.TICKET_ID,
    LEFT(t2.TEXT, 80) AS preview,
    AI_SIMILARITY(t1.TEXT, t2.TEXT) AS similarity
FROM SUPPORT_TICKETS t1, SUPPORT_TICKETS t2
WHERE t1.TICKET_ID = 'T004'
  AND t2.TICKET_ID != 'T004'
  AND t2.LANGUAGE = 'en'
ORDER BY similarity DESC
LIMIT 3;


-- ============================================================================
-- 3. SUMMARIZE — Per-row text condensation
-- ============================================================================

-- Summarize long tickets into dashboard-friendly previews
SELECT 
    TICKET_ID,
    LENGTH(TEXT) AS original_length,
    SNOWFLAKE.CORTEX.SUMMARIZE(TEXT) AS summary,
    LENGTH(SNOWFLAKE.CORTEX.SUMMARIZE(TEXT)) AS summary_length
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en' AND LENGTH(TEXT) > 100
LIMIT 5;


-- ============================================================================
-- 4. AI_AGG — Custom aggregation with instructions
-- ============================================================================

-- Aggregate all complaints into a single executive summary
SELECT AI_AGG(TEXT, 
    'Summarize the top 3 customer complaints and suggest one action per complaint'
) AS executive_summary
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en' AND RATING <= 2;

-- Aggregate by channel
SELECT 
    CHANNEL,
    COUNT(*) AS ticket_count,
    AI_AGG(TEXT, 'What is the common theme across these tickets?') AS theme
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
GROUP BY CHANNEL;


-- ============================================================================
-- 5. AI_SUMMARIZE_AGG — Auto-summarize grouped rows
-- ============================================================================

-- No instruction needed — just summarize what's there
SELECT 
    CATEGORY,
    COUNT(*) AS tickets,
    AI_SUMMARIZE_AGG(TEXT) AS summary
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en' AND CATEGORY != 'unknown'
GROUP BY CATEGORY;


-- ============================================================================
-- VALUE CHECK
-- ============================================================================
/*
In 25 minutes you:
  ✓ Generated embeddings for semantic search (AI_EMBED)
  ✓ Found similar tickets without keyword matching (AI_SIMILARITY)
  ✓ Condensed long text for dashboards (SUMMARIZE)
  ✓ Created executive summaries across rows (AI_AGG)
  ✓ Auto-summarized grouped data (AI_SUMMARIZE_AGG)

Traditional approach: sentence-transformers + FAISS/Pinecone + MapReduce + chunking
This approach: 5 SQL functions, no vector DB, no context window limits

ALL 14 FUNCTIONS NOW COVERED. Next we build production value.

NEXT: Lab 04 — Production Value Patterns
*/
