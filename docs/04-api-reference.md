# API Reference

Specifications for all API procedures (Pattern 1+3) and REST endpoints (Pattern 2).

---

## SQL Procedures (Pattern 1 + 3)

Call via Snow CLI, SQL API, or any Snowflake client.

### ANALYZE_TEXT

Full multi-function analysis pipeline.

```sql
CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT NULL,
    p_aspects ARRAY DEFAULT NULL
)
```

| Parameter | Default | Description |
|-----------|---------|-------------|
| p_text | required | Text to analyze (1-50,000 chars) |
| p_categories | `['general','technical','billing','complaint']` | Classification labels |
| p_aspects | `['quality','service','price']` | Sentiment aspects |

**Response (SUCCESS):**
```json
{
  "status": "SUCCESS",
  "category": "billing",
  "sentiment": {"categories": [{"name": "quality", "sentiment": "negative"}, ...]},
  "redacted": "Text with [PII] masked",
  "summary": "Condensed version of input",
  "input_length": 142,
  "timestamp": "2026-07-02T10:30:00Z"
}
```

**Response (ERROR):**
```json
{
  "status": "ERROR",
  "error": "Input text is empty or null",
  "timestamp": "2026-07-02T10:30:00Z"
}
```

---

### CLASSIFY

Single-purpose classification.

```sql
CALL AI_SERVICES.PUBLIC.CLASSIFY(
    p_text VARCHAR,
    p_categories ARRAY DEFAULT NULL
)
```

| Parameter | Default | Description |
|-----------|---------|-------------|
| p_text | required | Text to classify |
| p_categories | `['positive','negative','neutral']` | Labels |

**Response:**
```json
{"status": "SUCCESS", "label": "positive", "timestamp": "..."}
```

---

### REDACT

PII masking.

```sql
CALL AI_SERVICES.PUBLIC.REDACT(p_text VARCHAR)
```

**Response:**
```json
{"status": "SUCCESS", "redacted": "[NAME] lives at [ADDRESS]", "timestamp": "..."}
```

---

### TRANSLATE

Language translation.

```sql
CALL AI_SERVICES.PUBLIC.TRANSLATE(
    p_text VARCHAR,
    p_target_lang VARCHAR DEFAULT 'en',
    p_source_lang VARCHAR DEFAULT ''
)
```

| Parameter | Default | Description |
|-----------|---------|-------------|
| p_text | required | Text to translate |
| p_target_lang | `'en'` | Target language code |
| p_source_lang | `''` (auto-detect) | Source language code |

**Language codes:** ar, zh, cs, nl, en, fi, fr, de, el, he, hi, it, ja, ko, no, pl, pt, ro, ru, es, sv, tr

---

### COMPARE_TEXTS

Semantic similarity.

```sql
CALL AI_SERVICES.PUBLIC.COMPARE_TEXTS(
    p_text1 VARCHAR,
    p_text2 VARCHAR
)
```

**Response:**
```json
{"status": "SUCCESS", "similarity": 0.847, "timestamp": "..."}
```

---

## REST Endpoints (Pattern 2: SPCS)

Base URL: `https://<your-spcs-ingress-url>`

### GET /health

```bash
curl "$ENDPOINT/health"
```

```json
{"status": "healthy", "service": "ai-services-api", "version": "1.0.0"}
```

---

### POST /v1/analyze

```bash
curl -X POST "$ENDPOINT/v1/analyze" \
  -H "Content-Type: application/json" \
  -d '{
    "text": "Ahmed (ahmed@co.com) says quality is terrible but price is good",
    "categories": ["quality", "pricing", "service"],
    "aspects": ["quality", "price", "delivery"]
  }'
```

```json
{
  "status": "SUCCESS",
  "category": "quality",
  "sentiment": {"categories": [...]},
  "redacted": "[NAME] ([EMAIL]) says quality is terrible but price is good",
  "summary": "Customer reports poor quality but satisfied with pricing.",
  "latency_ms": 1240
}
```

---

### POST /v1/classify

```bash
curl -X POST "$ENDPOINT/v1/classify" \
  -H "Content-Type: application/json" \
  -d '{"text": "I need a refund for my order", "categories": ["billing","technical","shipping"]}'
```

```json
{"status": "SUCCESS", "label": "billing"}
```

---

### POST /v1/redact

```bash
curl -X POST "$ENDPOINT/v1/redact" \
  -H "Content-Type: application/json" \
  -d '{"text": "Contact John Smith at john@email.com, SSN 123-45-6789"}'
```

```json
{"status": "SUCCESS", "redacted": "Contact [NAME] at [EMAIL], SSN [SSN]"}
```

---

### POST /v1/translate

```bash
curl -X POST "$ENDPOINT/v1/translate" \
  -H "Content-Type: application/json" \
  -d '{"text": "مرحبا بالعالم", "target_language": "en"}'
```

```json
{"status": "SUCCESS", "translated": "Hello world", "target_language": "en"}
```

---

### POST /v1/similarity

```bash
curl -X POST "$ENDPOINT/v1/similarity" \
  -H "Content-Type: application/json" \
  -d '{"text1": "I love this product", "text2": "This product is amazing"}'
```

```json
{"status": "SUCCESS", "similarity": 0.847}
```

---

### POST /v1/embed

```bash
curl -X POST "$ENDPOINT/v1/embed" \
  -H "Content-Type: application/json" \
  -d '{"text": "semantic search query"}'
```

```json
{"status": "SUCCESS", "vector": [0.023, -0.145, 0.891, ...]}
```

---

## Error Handling

All endpoints return consistent error format:

```json
{"status": "ERROR", "error": "Description of what went wrong"}
```

| HTTP Code | Cause |
|-----------|-------|
| 200 | Success (check `status` field) |
| 422 | Validation error (empty text, exceeds max length) |
| 500 | AI function error (model unavailable, token limit) |

---

## Rate Limits

| Pattern | Limit | Controlled By |
|---------|-------|---------------|
| SQL API | Snowflake account limits | Account-level |
| SPCS | Container capacity (2 workers default) | Scale compute pool |
| Procedures | No built-in limit | Add logic to procedures |

---

**Next:** [Troubleshooting](05-troubleshooting.md)
