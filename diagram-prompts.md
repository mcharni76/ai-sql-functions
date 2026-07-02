# Diagram Prompts for "Snowflake AI SQL Functions as APIs" Article

---

## art-00-cover.png (Infographic, Portrait)

```
Create a professional infographic in flat design style. Clean vectors, sharp edges, NO hand-drawn aesthetic. White background. Dimensions: 1200x1500 portrait.

Title at top (bold, dark #1F2937): "Snowflake AI SQL Functions"
Subtitle (lighter, #6B7280): "14 Functions. Zero Infrastructure. Exposed as APIs."

PRIMARY VISUAL (center, ~60% of image):
A layered vertical flow with 3 distinct zones:

TOP ZONE (labeled "Data Layer - Snowflake"):
- A rounded rectangle in Snowflake Blue (#29B5E8) containing a grid of 14 small icons/badges representing each AI function (AI_COMPLETE, AI_CLASSIFY, AI_FILTER, etc.) arranged in a 4x4 grid minus 2.
- Each badge has a tiny icon (brain, tag, funnel, magnifying glass, heart, lock, document, microphone, globe, cube, link, stack, compress, file) with the function name below in tiny text.

MIDDLE ZONE (labeled "API Layer"):
- Three horizontal cards side by side:
  Card 1: "SQL API" with a simple REST icon (green #10B981 border)
  Card 2: "SPCS FastAPI" with a container icon (blue #2563EB border)
  Card 3: "Service Function" with a function icon (teal #0D9488 border)
- Arrows flowing DOWN from the Snowflake zone into each card.

BOTTOM ZONE (labeled "Consumers"):
- Five small icons in a row: Mobile App, Web Portal, Partner System, Dashboard, IoT Device
- Arrows flowing UP from the API layer into consumers.

SIDE ANNOTATIONS (right side, small text):
- "Zero data egress"
- "RBAC enforced"
- "Pay per token"
- "30+ models"

BOTTOM STRIP:
Three stat boxes in a row:
- "14" / "AI Functions"
- "50-100x" / "Faster Development"
- "0" / "Infrastructure to Manage"

Color palette: Snowflake Blue (#29B5E8), Green (#10B981), Dark Gray (#374151), Amber (#F59E0B), White background.
```

---

## art-01-problem.png (Hand-drawn, Landscape)

```
Create a technical diagram in a hand-drawn sketch style (Excalidraw aesthetic with slightly wobbly lines and hand-written font). White background. Dimensions: 1200x600 pixels.

Title (top-left, bold): "The Traditional AI Pipeline (7 Layers of Pain)"

LAYOUT: Left-to-right flow showing complexity.

LEFT SIDE (source):
- A cylinder labeled "Snowflake" (Snowflake Blue #29B5E8) with "10K rows" inside.

CENTER (the mess):
A tangled flow with 7 numbered steps, each a separate small box connected by wobbly arrows:
1. "Python Service" (gray box on EC2 icon)
2. "API Key Management" (amber lock icon)
3. "Rate Limit Logic" (red stopwatch)
4. "Retry/Backoff" (red circular arrow)
5. "Batch Processor" (gray gear)
6. "Cost Monitor" (amber dollar sign)
7. "Write-Back Service" (gray arrow pointing right)

All boxes connected by messy, crossing arrows in Red (#EF4444) suggesting complexity.

RIGHT SIDE (destination):
- Same Snowflake cylinder with "Results" label.

BOTTOM (contrast):
A single clean green arrow (#10B981) labeled "OR:" going directly from left Snowflake to right Snowflake, with one SQL statement floating above it:
"SELECT AI_CLASSIFY(text, [...]) FROM table"

Style notes:
- The top path should look chaotic and overwhelming (red, messy arrows, many boxes)
- The bottom path should look elegant and simple (one green arrow, one SQL line)
- Size contrast: top path takes 80% of vertical space, bottom path is a thin clean line at bottom
```

---

## art-02-functions.png (Hand-drawn, Landscape)

```
Create a technical diagram in a hand-drawn sketch style (Excalidraw aesthetic with slightly wobbly lines and hand-written font). White background. Dimensions: 1200x800 pixels.

Title (top-left, bold): "14 AI Functions, 4 Categories"

LAYOUT: 2x2 grid of rounded rectangles, each containing a category of functions.

TOP-LEFT box (Snowflake Blue #29B5E8 border, light blue fill):
Label: "Text Intelligence"
Contents (as a small stacked list):
- AI_COMPLETE (brain icon)
- AI_CLASSIFY (tag icon)
- AI_FILTER (funnel icon)
- AI_SENTIMENT (heart icon)
- AI_REDACT (lock icon)

TOP-RIGHT box (Green #10B981 border, light green fill):
Label: "Document Intelligence"
Contents:
- AI_EXTRACT (magnifying glass)
- AI_PARSE_DOCUMENT (document icon)
- AI_TRANSCRIBE (microphone icon)

BOTTOM-LEFT box (Amber #F59E0B border, light amber fill):
Label: "Language & Embeddings"
Contents:
- AI_TRANSLATE (globe icon)
- AI_EMBED (cube icon)
- AI_SIMILARITY (link/chain icon)

BOTTOM-RIGHT box (Teal #0D9488 border, light teal fill):
Label: "Aggregation"
Contents:
- AI_AGG (stack icon)
- AI_SUMMARIZE_AGG (compress icon)
- SUMMARIZE (file icon)

CENTER (where all 4 boxes meet):
A small Snowflake logo with text "SQL-native" and "Zero infrastructure"

Style notes:
- Each box should feel like a hand-drawn card
- Icons are simple sketched symbols, not detailed
- The center Snowflake logo ties everything together
- Color coding makes categories instantly scannable
```

---

## art-03-api-patterns.png (Hand-drawn, Landscape)

```
Create a technical diagram in a hand-drawn sketch style (Excalidraw aesthetic with slightly wobbly lines and hand-written font). White background. Dimensions: 1200x700 pixels.

Title (top-left, bold): "3 API Exposure Patterns"

LAYOUT: Three vertical columns, each showing one pattern.

COLUMN 1 (left third):
Header: "Pattern 1: SQL API" (green #10B981 underline)
Vertical flow (top to bottom):
- "App" (small phone icon)
- Arrow down labeled "HTTPS POST"
- "SQL API" (rounded box with REST icon)
- Arrow down labeled "SELECT AI_CLASSIFY(...)"
- "Snowflake" (cylinder, Snowflake Blue)
Bottom label: "Setup: 5 min | Latency: 500ms-2s"

COLUMN 2 (middle third):
Header: "Pattern 2: SPCS Container" (blue #2563EB underline)
Vertical flow:
- "App" (small phone icon)
- Arrow down labeled "REST /v1/analyze"
- "FastAPI in SPCS" (rounded box with container icon, blue border)
- Arrow down labeled "session.sql(...)"
- "Snowflake" (cylinder, Snowflake Blue)
Bottom label: "Setup: 2-3h | Latency: 100-500ms"

COLUMN 3 (right third):
Header: "Pattern 3: Stored Proc + SQL API" (amber #F59E0B underline)
Vertical flow:
- "App" (small phone icon)
- Arrow down labeled "HTTPS POST"
- "SQL API" (rounded box)
- Arrow down labeled "CALL ANALYZE_TEXT(?)"
- "Procedure" (rounded box with gear, amber border)
- Arrow down
- "Snowflake" (cylinder, Snowflake Blue)
Bottom label: "Setup: 30 min | Latency: 500ms-2s"

BOTTOM (spanning all columns):
A horizontal scale with three markers:
"Simple ←——— Complexity ———→ Flexible"
Pattern 1 on far left, Pattern 3 in middle, Pattern 2 on far right.

Style notes:
- Each column is visually balanced
- Green/Blue/Amber color coding matches the headers
- The bottom scale helps readers choose immediately
- Arrows are clean downward flows (no crossing)
```
