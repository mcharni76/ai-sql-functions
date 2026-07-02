/*
================================================================================
LAB 02: DOCUMENT & MEDIA INTELLIGENCE
================================================================================
AI_EXTRACT | AI_PARSE_DOCUMENT | AI_TRANSCRIBE | AI_TRANSLATE

Duration: 25 minutes
Run as: AI_LAB_ADMIN

LEARNING OBJECTIVES:
1. Extract structured data from text with AI_EXTRACT
2. Parse documents (OCR + layout) with AI_PARSE_DOCUMENT
3. Transcribe audio with AI_TRANSCRIBE
4. Translate between 23 languages with AI_TRANSLATE

VALUE DEMONSTRATED:
- Process PDFs, images, audio without Python
- No Tesseract, no Whisper, no Google Translate API
- Works on staged files natively
================================================================================
*/

USE ROLE AI_LAB_ADMIN;
USE DATABASE AI_FUNCTIONS_LAB;
USE SCHEMA LAB;
USE WAREHOUSE AI_LAB_WH;


-- ============================================================================
-- 1. AI_EXTRACT — Pull structured data from text
-- ============================================================================

-- Extract entities from a ticket
SELECT AI_EXTRACT(
    text => 'I''ve been waiting 3 weeks for my refund. My account number is AC-2026-7891. 
             Invoice #INV-2026-4521 for reference. Contact me at fatima.n@gmail.com.',
    responseFormat => {
        'account_number': 'What is the account number?',
        'invoice_number': 'What is the invoice number?',
        'email': 'What is the email address?',
        'issue': 'What is the main complaint?',
        'wait_time': 'How long has the customer been waiting?'
    }
) AS extracted;

-- Extract from all tickets at once
SELECT 
    TICKET_ID,
    AI_EXTRACT(
        text => TEXT,
        responseFormat => {
            'issue': 'Main issue in 5 words or less',
            'urgency': 'HIGH, MEDIUM, or LOW',
            'action_needed': 'What should support do?'
        }
    ) AS extracted
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'en'
LIMIT 5;


-- ============================================================================
-- 2. AI_PARSE_DOCUMENT — OCR + Layout extraction
-- ============================================================================
/*
AI_PARSE_DOCUMENT works on staged files (PDF, PNG, JPG, etc.)

If you have files staged:
  SELECT AI_PARSE_DOCUMENT(
      file => TO_FILE('@MY_STAGE', 'invoice.pdf'),
      mode => 'LAYOUT'
  ):content::VARCHAR AS text;

Modes:
  - 'OCR': Raw text extraction (scanned docs)
  - 'LAYOUT': Preserves structure as markdown (modern PDFs)

For this lab, we demonstrate the pattern without requiring staged files:
*/

-- Simulate document extraction pattern (works without file stage)
SELECT AI_COMPLETE(
    'llama3.1-8b',
    'You are a document parser. Extract all key-value pairs from this invoice text:

INVOICE #INV-2026-4521
Date: 2026-06-15
Vendor: CloudTech Solutions
Amount: $4,520.00
Due Date: 2026-07-15
Payment Terms: Net 30
Status: Overdue

Return as JSON.',
    {'temperature': 0, 'max_tokens': 200}
)::VARCHAR AS parsed_invoice;

/*
PRODUCTION PATTERN (with staged files):

-- Parse a PDF
SELECT AI_PARSE_DOCUMENT(
    TO_FILE('@INVOICES', 'invoice_001.pdf'),
    OBJECT_CONSTRUCT('mode', 'LAYOUT')
):content::VARCHAR AS invoice_text;

-- Then extract structured fields from parsed text
SELECT AI_EXTRACT(
    text => (SELECT AI_PARSE_DOCUMENT(TO_FILE('@INVOICES','invoice_001.pdf'),
             OBJECT_CONSTRUCT('mode','LAYOUT')):content::VARCHAR),
    responseFormat => {'vendor':'Vendor name?', 'amount':'Total?', 'due_date':'Due date?'}
);
*/


-- ============================================================================
-- 3. AI_TRANSCRIBE — Audio/Video to text
-- ============================================================================
/*
AI_TRANSCRIBE converts audio/video files to text with timestamps.

SYNTAX:
  AI_TRANSCRIBE(TO_FILE('@STAGE', 'recording.mp3'))
  AI_TRANSCRIBE(TO_FILE('@STAGE', 'meeting.mp4'), {'timestamp_granularity':'speaker'})

Supported: FLAC, MP3, OGG, WAV, WEBM, MKV, MP4
Languages: 30+ (auto-detected)
Max: 700MB, 120 min (60 min with timestamps)

PRODUCTION PATTERN (with staged audio):

SELECT 
    RELATIVE_PATH,
    AI_TRANSCRIBE(TO_FILE(FILE_URL)):text::VARCHAR AS transcript
FROM DIRECTORY(@CALL_RECORDINGS)
WHERE RELATIVE_PATH LIKE '%.mp3'
LIMIT 5;
*/

-- Demonstrate what you'd DO with transcription results:
-- (Transcribe → Classify → Extract action items)
SELECT AI_COMPLETE(
    'llama3.1-8b',
    'This is a transcript from a customer support call:

"Hi, I''m calling about my account. My name is Ahmed and I placed order #ORD-5521 
last week. It still shows as processing. I was told it would ship in 2 days. 
Can someone look into this? My number is 555-0123."

Extract: 1) Customer name, 2) Order number, 3) Issue, 4) Phone number, 5) Urgency level',
    {'temperature': 0, 'max_tokens': 150}
)::VARCHAR AS call_analysis;


-- ============================================================================
-- 4. AI_TRANSLATE — 23 languages, auto-detect
-- ============================================================================

-- Translate Arabic tickets to English
SELECT 
    TICKET_ID,
    TEXT AS original,
    AI_TRANSLATE(TEXT, 'ar', 'en') AS english
FROM SUPPORT_TICKETS
WHERE LANGUAGE = 'ar';

-- Auto-detect source language (empty string = auto)
SELECT AI_TRANSLATE('Bonjour, je voudrais un remboursement', '', 'en') AS detected;

-- Build a unified view: ALL tickets in English
CREATE OR REPLACE VIEW V_TICKETS_ENGLISH AS
SELECT
    TICKET_ID,
    CREATED_AT,
    CHANNEL,
    CATEGORY,
    CASE 
        WHEN LANGUAGE = 'en' THEN TEXT
        ELSE AI_TRANSLATE(TEXT, '', 'en')
    END AS TEXT_EN,
    LANGUAGE AS ORIGINAL_LANGUAGE,
    RATING
FROM SUPPORT_TICKETS;

SELECT TICKET_ID, ORIGINAL_LANGUAGE, LEFT(TEXT_EN, 80) AS preview
FROM V_TICKETS_ENGLISH
LIMIT 5;


-- ============================================================================
-- VALUE CHECK
-- ============================================================================
/*
In 25 minutes you:
  ✓ Extracted structured fields from unstructured text (AI_EXTRACT)
  ✓ Learned how to parse PDFs/images (AI_PARSE_DOCUMENT pattern)
  ✓ Learned audio transcription pipeline (AI_TRANSCRIBE pattern)
  ✓ Translated bilingual data into a unified English view (AI_TRANSLATE)

Traditional approach: Tesseract + Whisper + Google Translate + custom parsers
This approach: 4 SQL functions, works on stage files natively

NEXT: Lab 03 — Embeddings & Search
*/
