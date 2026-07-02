# Function Reference

All 14 Snowflake Cortex AI SQL Functions with syntax, parameters, and examples.

---

## Text Intelligence

### AI_COMPLETE

General-purpose LLM completion.

```sql
AI_COMPLETE(model, prompt [, options])
```

| Parameter | Type | Description |
|-----------|------|-------------|
| model | VARCHAR | Model name (literal string required) |
| prompt | VARCHAR/OBJECT | Text prompt or PROMPT() object |
| options | OBJECT | `{temperature, max_tokens, top_p, guardrails}` |

**Models:** `llama3.1-8b`, `llama3.1-70b`, `claude-sonnet-4-6`, `deepseek-r1`, `llama4-maverick`

```sql
SELECT AI_COMPLETE('llama3.1-70b', 'Summarize: ' || feedback_text,
    {'temperature': 0, 'max_tokens': 200}) AS summary
FROM feedback LIMIT 5;
```

---

### AI_CLASSIFY

Classify text/images into categories.

```sql
AI_CLASSIFY(input, categories [, config])
```

| Parameter | Type | Description |
|-----------|------|-------------|
| input | VARCHAR/FILE | Text or image to classify |
| categories | ARRAY | Labels (max 100, recommend < 20) |
| config | OBJECT | `{output_mode, task_description}` |

```sql
SELECT AI_CLASSIFY(ticket_text, 
    ARRAY_CONSTRUCT('billing', 'technical', 'general', 'fraud')
):labels[0]::VARCHAR AS category
FROM tickets;
```

---

### AI_FILTER

Boolean condition check with natural language.

```sql
AI_FILTER(prompt_object)
AI_FILTER(condition, image)
```

Returns: **BOOLEAN** (TRUE/FALSE)

```sql
SELECT * FROM reviews
WHERE AI_FILTER(PROMPT('Customer is satisfied: {0}', review_text));
```

---

### AI_SENTIMENT

Aspect-based sentiment analysis.

```sql
AI_SENTIMENT(text [, aspects])
```

| Parameter | Type | Description |
|-----------|------|-------------|
| text | VARCHAR | Text to analyze |
| aspects | ARRAY | Up to 10 custom aspects |

Returns: OBJECT with `categories` array (each has `name` + `sentiment`)

```sql
SELECT AI_SENTIMENT(review, ARRAY_CONSTRUCT('food', 'service', 'price')) FROM reviews;
```

---

### AI_REDACT

PII detection and masking.

```sql
AI_REDACT(text [, categories] [, return_errors] [, mode])
```

| Mode | Returns |
|------|---------|
| `'redact'` (default) | Text with PII replaced: `[NAME]`, `[EMAIL]` |
| `'detect'` | OBJECT with span positions and categories |

```sql
SELECT AI_REDACT('John Smith, john@email.com, SSN 123-45-6789');
-- Result: '[NAME], [EMAIL], SSN [SSN]'
```

---

## Document Intelligence

### AI_EXTRACT

Extract structured data from text or files.

```sql
AI_EXTRACT(text => ..., responseFormat => ...)
AI_EXTRACT(file => TO_FILE(...), responseFormat => ...)
```

```sql
SELECT AI_EXTRACT(
    file => TO_FILE('@docs', 'invoice.pdf'),
    responseFormat => {'vendor': 'Vendor name?', 'total': 'Total amount?', 'date': 'Invoice date?'}
) AS extracted;
```

---

### AI_PARSE_DOCUMENT

Full text extraction with OCR/layout.

```sql
AI_PARSE_DOCUMENT(file, options)
```

| Mode | Description |
|------|-------------|
| `'OCR'` | Raw text extraction |
| `'LAYOUT'` | Text + structure (markdown) |

```sql
SELECT AI_PARSE_DOCUMENT(
    TO_FILE('@stage', 'report.pdf'),
    OBJECT_CONSTRUCT('mode', 'LAYOUT')
):content::VARCHAR AS text;
```

---

### AI_TRANSCRIBE

Audio/video transcription with timestamps.

```sql
AI_TRANSCRIBE(file [, options])
```

| Option | Values |
|--------|--------|
| timestamp_granularity | `'word'`, `'speaker'` |

Formats: FLAC, MP3, OGG, WAV, WEBM, MKV, MP4

```sql
SELECT AI_TRANSCRIBE(
    TO_FILE('@calls', 'meeting.mp3'),
    OBJECT_CONSTRUCT('timestamp_granularity', 'speaker')
):text::VARCHAR AS transcript;
```

---

## Language & Embeddings

### AI_TRANSLATE

Multi-language translation (23 languages).

```sql
AI_TRANSLATE(text, source_language, target_language)
```

Use `''` for source to auto-detect.

```sql
SELECT AI_TRANSLATE(feedback_text, '', 'en') AS english FROM feedback;
```

---

### AI_EMBED

Generate vector embeddings.

```sql
AI_EMBED(model, input)
```

| Model | Dimensions | Input |
|-------|-----------|-------|
| `snowflake-arctic-embed-l-v2.0` | 1024 | Text |
| `voyage-multimodal-3` | 1024 | Text + Images |

```sql
SELECT AI_EMBED('snowflake-arctic-embed-l-v2.0', 'search query') AS vector;
```

---

### AI_SIMILARITY

Semantic similarity score between two inputs.

```sql
AI_SIMILARITY(input1, input2 [, config])
```

Returns: FLOAT (0 to 1, where 1 = identical meaning)

```sql
SELECT AI_SIMILARITY('I love this', 'This is amazing') AS score;
-- ~0.85
```

---

## Aggregation & Summarization

### AI_AGG

Custom aggregation with natural language instruction.

```sql
AI_AGG(column, instruction)
```

Works with GROUP BY. No context window limit.

```sql
SELECT department, AI_AGG(feedback, 'List the top 3 complaints')
FROM tickets GROUP BY department;
```

---

### AI_SUMMARIZE_AGG

Summarize a column of text (no instruction needed).

```sql
AI_SUMMARIZE_AGG(column)
```

```sql
SELECT product_id, AI_SUMMARIZE_AGG(review) AS summary
FROM reviews GROUP BY product_id;
```

---

### SUMMARIZE

Per-row text summarization.

```sql
SNOWFLAKE.CORTEX.SUMMARIZE(text)
```

```sql
SELECT SNOWFLAKE.CORTEX.SUMMARIZE(description) AS summary
FROM reports WHERE priority = 'CRITICAL';
```

---

## Helper Functions

| Function | Purpose | Example |
|----------|---------|---------|
| `PROMPT()` | Build prompts with placeholders | `PROMPT('Analyze {0} for {1}', col1, col2)` |
| `TO_FILE()` | Reference staged files | `TO_FILE('@stage', 'file.pdf')` |
| `DIRECTORY()` | List stage files | `SELECT * FROM DIRECTORY(@stage)` |

---

**Next:** [API Reference](04-api-reference.md)
