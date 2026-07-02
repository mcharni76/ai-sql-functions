#!/bin/bash
# ==============================================================================
# deploy.sh — End-to-end deployment of AI Services
# ==============================================================================
# Usage:
#   ./scripts/deploy.sh <connection-name> [--spcs]
#
# Arguments:
#   connection-name  Snow CLI connection with ACCOUNTADMIN (for setup)
#   --spcs          Also deploy SPCS container (Pattern 2)
#
# Examples:
#   ./scripts/deploy.sh my-admin-conn              # SQL API only (Pattern 1+3)
#   ./scripts/deploy.sh my-admin-conn --spcs       # Full deployment with SPCS
#
# Prerequisites:
#   - Snow CLI installed and configured
#   - Connection with ACCOUNTADMIN role
#   - Docker (only if --spcs flag)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

log() { echo -e "${BLUE}[deploy]${NC} $1"; }
success() { echo -e "${GREEN}[✓]${NC} $1"; }
error() { echo -e "${RED}[✗]${NC} $1" && exit 1; }

# Parse arguments
CONNECTION="${1:-}"
DEPLOY_SPCS=false

if [ -z "$CONNECTION" ]; then
    echo "Usage: ./scripts/deploy.sh <connection-name> [--spcs]"
    echo ""
    echo "  connection-name  Snow CLI connection with ACCOUNTADMIN"
    echo "  --spcs          Deploy SPCS container (Pattern 2)"
    exit 1
fi

shift
while [[ $# -gt 0 ]]; do
    case $1 in
        --spcs) DEPLOY_SPCS=true; shift ;;
        *) error "Unknown argument: $1" ;;
    esac
done

# Verify Snow CLI
if ! command -v snow &> /dev/null; then
    error "Snow CLI not found. Install: pip install snowflake-cli"
fi

# Verify connection
log "Verifying connection '$CONNECTION'..."
snow sql -q "SELECT CURRENT_ACCOUNT() AS account, CURRENT_ROLE() AS role" -c "$CONNECTION" > /dev/null 2>&1 || \
    error "Connection '$CONNECTION' failed. Check: snow connection test -c $CONNECTION"
success "Connection verified"

# Step 1: Run setup (RBAC + infrastructure)
log "Running 00_setup.sql (RBAC + database + warehouse)..."
snow sql -f "$PROJECT_DIR/sql/00_setup.sql" -c "$CONNECTION" || \
    error "Setup failed. Check your connection has ACCOUNTADMIN privileges."
success "Infrastructure created"

# Step 2: Run API objects
log "Running 01_api_objects.sql (procedures + functions)..."
snow sql -f "$PROJECT_DIR/sql/01_api_objects.sql" -c "$CONNECTION" || \
    error "API objects creation failed."
success "API procedures deployed"

# Step 3: SPCS deployment (if requested)
if [ "$DEPLOY_SPCS" = true ]; then
    log "Deploying SPCS container..."
    
    if ! command -v docker &> /dev/null; then
        error "Docker not found. Required for SPCS deployment."
    fi
    
    # Get repository URL
    REPO_URL=$(snow sql -q "SELECT SYSTEM\$GET_REPOSITORY_URL('AI_SERVICES.INTERNAL.AI_SERVICES_REPO')" -c "$CONNECTION" --format json 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin)[0][list(json.load(open('/dev/stdin'))[0].keys())[0]])" 2>/dev/null || echo "")
    
    if [ -z "$REPO_URL" ]; then
        log "Getting repository URL..."
        REPO_URL=$(snow sql -q "SHOW IMAGE REPOSITORIES IN SCHEMA AI_SERVICES.INTERNAL" -c "$CONNECTION" --format json 2>/dev/null | python3 -c "import sys,json; data=json.load(sys.stdin); print(data[0].get('repository_url',''))" 2>/dev/null || echo "")
    fi
    
    if [ -z "$REPO_URL" ]; then
        error "Could not determine image repository URL. Verify AI_SERVICES.INTERNAL.AI_SERVICES_REPO exists."
    fi
    
    log "Repository URL: $REPO_URL"
    
    # Build and push Docker image
    log "Building Docker image..."
    docker build -t ai-api:latest "$PROJECT_DIR/spcs/" || error "Docker build failed"
    
    log "Tagging image..."
    docker tag ai-api:latest "$REPO_URL/ai_api:latest"
    
    log "Logging into Snowflake registry..."
    snow spcs image-registry login -c "$CONNECTION" || error "Registry login failed"
    
    log "Pushing image (this may take a few minutes)..."
    docker push "$REPO_URL/ai_api:latest" || error "Image push failed"
    
    # Deploy service
    log "Creating SPCS service..."
    snow sql -q "
        CREATE SERVICE IF NOT EXISTS AI_SERVICES.INTERNAL.AI_API_SERVICE
          IN COMPUTE POOL AI_SERVICES_POOL
          FROM SPECIFICATION \$\$
        spec:
          containers:
          - name: api
            image: /$REPO_URL/ai_api:latest
            readinessProbe:
              port: 8080
              path: /health
          endpoints:
          - name: api
            port: 8080
            public: true
        \$\$;
    " -c "$CONNECTION" || error "Service creation failed"
    
    success "SPCS service deployed"
    
    log "Service endpoint (may take 1-2 min to become ready):"
    snow sql -q "SHOW ENDPOINTS IN SERVICE AI_SERVICES.INTERNAL.AI_API_SERVICE" -c "$CONNECTION"
fi

# Final validation
echo ""
echo "================================================"
success "Deployment complete!"
echo "================================================"
echo ""
echo "Test via SQL API (Pattern 1 + 3):"
echo "  snow sql -q \"CALL AI_SERVICES.PUBLIC.ANALYZE_TEXT('Your text here')\" -c $CONNECTION"
echo ""
echo "Test classification:"
echo "  snow sql -q \"CALL AI_SERVICES.PUBLIC.CLASSIFY('Great product!')\" -c $CONNECTION"
echo ""
if [ "$DEPLOY_SPCS" = true ]; then
    echo "Test SPCS endpoint:"
    echo "  curl -X POST <endpoint-url>/v1/analyze -d '{\"text\":\"Your text here\"}'"
    echo ""
fi
echo "Teardown (removes everything):"
echo "  snow sql -f sql/99_teardown.sql -c $CONNECTION"
echo ""
