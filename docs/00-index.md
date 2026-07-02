# AI SQL Functions as APIs — Wiki

Documentation for deploying and operating Snowflake Cortex AI SQL Functions as REST APIs.

## Pages

| # | Page | Description |
|---|------|-------------|
| 01 | [Deployment Guide](01-deployment-guide.md) | Step-by-step setup for all 3 patterns |
| 02 | [RBAC Model](02-rbac-model.md) | Role hierarchy, grants, security model |
| 03 | [Function Reference](03-function-reference.md) | All 14 AI functions with syntax and examples |
| 04 | [API Reference](04-api-reference.md) | Procedure specs + SPCS REST endpoints |
| 05 | [Troubleshooting](05-troubleshooting.md) | Common errors, fixes, FAQs |
| 06 | [Cost & Monitoring](06-cost-monitoring.md) | Token pricing, usage tracking, alerts |

## Quick Links

- **Deploy in 2 minutes:** `./scripts/deploy.sh <connection>`
- **Teardown:** `snow sql -f sql/99_teardown.sql -c <connection>`
- **Test:** `snow sql -q "CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT('test')" -c <connection>`

## Prerequisites

| Requirement | Why |
|-------------|-----|
| Snowflake account | Any edition with Cortex access |
| Snow CLI | Automation runner (`pip install snowflake-cli`) |
| ACCOUNTADMIN role | Initial setup only (roles, grants, cross-region) |
| Docker | Only for SPCS deployment (Pattern 2) |
| Cortex AI availability | Check [regional availability](https://docs.snowflake.com/en/user-guide/snowflake-cortex/aisql-regional-availability) |
