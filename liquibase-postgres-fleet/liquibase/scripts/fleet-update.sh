#!/bin/bash
# ============================================================================
# FLEET DATABASE UPDATE SCRIPT
# ============================================================================
# Runs Liquibase updates across multiple PostgreSQL databases with:
# - Parallel execution (configurable)
# - Detailed error reporting
# - JSON summary report
# - Dry-run capability
#
# Usage:
#   ./fleet-update.sh [OPTIONS]
#
# Options:
#   -f, --file FILE       Database list file (default: databases.txt)
#   -c, --command CMD     Liquibase command (default: update)
#   -p, --parallel N      Max parallel jobs (default: 10)
#   -d, --dry-run         Show what would be done without executing
#   -t, --tag TAG         Tag for rollback point (used with update)
#   -r, --rollback TAG    Rollback to specified tag
#   -s, --status          Check status only (pending changesets)
#   -v, --verbose         Verbose output
#   -h, --help            Show this help
#
# ============================================================================

set -euo pipefail

# Configuration defaults
DB_LIST_FILE="databases.txt"
LIQUIBASE_CMD="update"
MAX_PARALLEL=10
DRY_RUN=false
VERBOSE=false
TAG=""
ROLLBACK_TAG=""
STATUS_ONLY=false

# Directories
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHANGELOG_DIR="${SCRIPT_DIR}/../liquibase/changelogs"
REPORTS_DIR="${SCRIPT_DIR}/../reports"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
REPORT_FILE="${REPORTS_DIR}/fleet_update_${TIMESTAMP}.json"
LOG_DIR="${REPORTS_DIR}/logs_${TIMESTAMP}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Counters (using temp files for parallel safety)
TEMP_DIR=$(mktemp -d)
trap "rm -rf ${TEMP_DIR}" EXIT

# ============================================================================
# Functions
# ============================================================================

usage() {
    head -40 "$0" | grep -E "^#" | sed 's/^# //' | sed 's/^#//'
    exit 0
}

log() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

log_error() {
    echo -e "${RED}[✗]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Parse database connection string
# Format: host:port:database:username:password
# Or: host:port:database (uses env vars for credentials)
parse_db_string() {
    local db_string="$1"
    IFS=':' read -ra PARTS <<< "$db_string"
    
    DB_HOST="${PARTS[0]}"
    DB_PORT="${PARTS[1]:-5432}"
    DB_NAME="${PARTS[2]:-fleetdb}"
    DB_USER="${PARTS[3]:-${PGUSER:-admin}}"
    DB_PASS="${PARTS[4]:-${PGPASSWORD:-adminpass}}"
}

# Run Liquibase against a single database
run_liquibase() {
    local db_string="$1"
    local db_id="$2"
    
    parse_db_string "$db_string"
    
    local jdbc_url="jdbc:postgresql://${DB_HOST}:${DB_PORT}/${DB_NAME}"
    local log_file="${LOG_DIR}/${db_id}.log"
    local start_time=$(date +%s)
    local status="success"
    local error_msg=""
    local changesets_applied=0
    
    # Build Liquibase command
    local lb_args=(
        "--url=${jdbc_url}"
        "--username=${DB_USER}"
        "--password=${DB_PASS}"
        "--changeLogFile=changelogs/db.changelog-master.xml"
        "--logLevel=INFO"
    )
    
    # Add tag if specified
    if [[ -n "$TAG" && "$LIQUIBASE_CMD" == "update" ]]; then
        lb_args+=("--tag=${TAG}")
    fi
    
    # Determine the actual command
    local actual_cmd="$LIQUIBASE_CMD"
    if [[ "$STATUS_ONLY" == "true" ]]; then
        actual_cmd="status"
    elif [[ -n "$ROLLBACK_TAG" ]]; then
        actual_cmd="rollback"
        lb_args+=("--tag=${ROLLBACK_TAG}")
    fi
    
    if [[ "$VERBOSE" == "true" ]]; then
        log "Running: liquibase ${lb_args[*]} ${actual_cmd}"
    fi
    
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] Would run: liquibase ${actual_cmd} on ${DB_HOST}:${DB_PORT}/${DB_NAME}" >> "$log_file"
        status="dry-run"
    else
        # Execute Liquibase
        if docker run --rm \
            --network liquibase-postgres-fleet_default \
            -v "${SCRIPT_DIR}/../liquibase:/liquibase/changelog" \
            liquibase/liquibase:4.25 \
            "${lb_args[@]}" \
            "$actual_cmd" > "$log_file" 2>&1; then
            
            # Count applied changesets from log
            changesets_applied=$(grep -c "ChangeSet.*ran successfully" "$log_file" 2>/dev/null || echo "0")
            status="success"
        else
            status="failed"
            error_msg=$(tail -20 "$log_file" | grep -i "error\|exception" | head -5 || echo "Unknown error")
        fi
    fi
    
    local end_time=$(date +%s)
    local duration=$((end_time - start_time))
    
    # Write result to temp file for aggregation
    cat >> "${TEMP_DIR}/results.jsonl" <<EOF
{"db_id":"${db_id}","host":"${DB_HOST}","port":"${DB_PORT}","database":"${DB_NAME}","status":"${status}","duration_seconds":${duration},"changesets_applied":${changesets_applied},"error":"${error_msg//\"/\\\"}"}
EOF
    
    # Output status
    if [[ "$status" == "success" ]]; then
        log_success "${db_id}: ${DB_HOST}:${DB_PORT}/${DB_NAME} (${duration}s, ${changesets_applied} changesets)"
    elif [[ "$status" == "dry-run" ]]; then
        log_warn "${db_id}: ${DB_HOST}:${DB_PORT}/${DB_NAME} [DRY-RUN]"
    else
        log_error "${db_id}: ${DB_HOST}:${DB_PORT}/${DB_NAME} - ${error_msg}"
    fi
}

# Export function for parallel execution
export -f run_liquibase parse_db_string log log_success log_error log_warn
export TEMP_DIR LOG_DIR SCRIPT_DIR LIQUIBASE_CMD TAG ROLLBACK_TAG STATUS_ONLY DRY_RUN VERBOSE
export RED GREEN YELLOW BLUE NC
export PGUSER PGPASSWORD

# Generate summary report
generate_report() {
    local total=0
    local succeeded=0
    local failed=0
    local dry_run_count=0
    
    # Count results
    while IFS= read -r line; do
        total=$((total + 1))
        status=$(echo "$line" | jq -r '.status')
        case "$status" in
            success) succeeded=$((succeeded + 1)) ;;
            failed) failed=$((failed + 1)) ;;
            dry-run) dry_run_count=$((dry_run_count + 1)) ;;
        esac
    done < "${TEMP_DIR}/results.jsonl"
    
    # Generate JSON report
    cat > "$REPORT_FILE" <<EOF
{
    "timestamp": "$(date -Iseconds)",
    "command": "${LIQUIBASE_CMD}",
    "tag": "${TAG}",
    "dry_run": ${DRY_RUN},
    "summary": {
        "total": ${total},
        "succeeded": ${succeeded},
        "failed": ${failed},
        "dry_run": ${dry_run_count}
    },
    "databases": [
$(cat "${TEMP_DIR}/results.jsonl" | sed 's/$/,/' | sed '$ s/,$//')
    ]
}
EOF
    
    echo ""
    log "============================================"
    log "FLEET UPDATE SUMMARY"
    log "============================================"
    echo -e "Total databases:  ${total}"
    echo -e "Succeeded:        ${GREEN}${succeeded}${NC}"
    echo -e "Failed:           ${RED}${failed}${NC}"
    if [[ "$DRY_RUN" == "true" ]]; then
        echo -e "Dry-run:          ${YELLOW}${dry_run_count}${NC}"
    fi
    echo ""
    log "Report saved to: ${REPORT_FILE}"
    log "Logs saved to: ${LOG_DIR}/"
    
    # Exit with error if any failed
    if [[ $failed -gt 0 ]]; then
        log_error "Some databases failed. Check logs for details."
        exit 1
    fi
}

# ============================================================================
# Main
# ============================================================================

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -f|--file)
            DB_LIST_FILE="$2"
            shift 2
            ;;
        -c|--command)
            LIQUIBASE_CMD="$2"
            shift 2
            ;;
        -p|--parallel)
            MAX_PARALLEL="$2"
            shift 2
            ;;
        -d|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -t|--tag)
            TAG="$2"
            shift 2
            ;;
        -r|--rollback)
            ROLLBACK_TAG="$2"
            shift 2
            ;;
        -s|--status)
            STATUS_ONLY=true
            shift
            ;;
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        *)
            log_error "Unknown option: $1"
            usage
            ;;
    esac
done

# Validate database list file
if [[ ! -f "$DB_LIST_FILE" ]]; then
    log_error "Database list file not found: ${DB_LIST_FILE}"
    echo "Create a file with one database per line in format: host:port:database:user:password"
    exit 1
fi

# Create directories
mkdir -p "$REPORTS_DIR" "$LOG_DIR"

# Initialize results file
touch "${TEMP_DIR}/results.jsonl"

log "============================================"
log "FLEET DATABASE UPDATE"
log "============================================"
log "Database list: ${DB_LIST_FILE}"
log "Command: ${LIQUIBASE_CMD}"
log "Max parallel: ${MAX_PARALLEL}"
[[ -n "$TAG" ]] && log "Tag: ${TAG}"
[[ -n "$ROLLBACK_TAG" ]] && log "Rollback to: ${ROLLBACK_TAG}"
[[ "$DRY_RUN" == "true" ]] && log_warn "DRY-RUN MODE - No changes will be made"
log "============================================"
echo ""

# Count databases
DB_COUNT=$(grep -v '^#' "$DB_LIST_FILE" | grep -v '^$' | wc -l)
log "Processing ${DB_COUNT} databases..."
echo ""

# Run updates in parallel
db_index=0
grep -v '^#' "$DB_LIST_FILE" | grep -v '^$' | while IFS= read -r db_line; do
    db_index=$((db_index + 1))
    db_id=$(printf "db_%03d" $db_index)
    
    # Run with parallelism control
    while [[ $(jobs -r | wc -l) -ge $MAX_PARALLEL ]]; do
        sleep 0.5
    done
    
    run_liquibase "$db_line" "$db_id" &
done

# Wait for all jobs to complete
wait

# Generate report
generate_report
