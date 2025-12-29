#!/bin/bash
# ============================================================================
# LIQUIBASE HELPER COMMANDS
# ============================================================================
# Quick commands for local development and testing
# Run from the project root directory
# ============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"

cd "$PROJECT_DIR"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

log() {
    echo -e "${BLUE}[liquibase]${NC} $1"
}

case "${1:-help}" in
    # Start the Postgres container
    start-db)
        log "Starting PostgreSQL..."
        docker compose up -d postgres
        log "Waiting for database to be ready..."
        sleep 5
        docker compose exec postgres pg_isready -U admin -d fleetdb
        echo -e "${GREEN}Database is ready!${NC}"
        ;;
    
    # Stop all containers
    stop)
        log "Stopping containers..."
        docker compose down
        ;;
    
    # Reset database (delete volume and recreate)
    reset-db)
        log "Resetting database..."
        docker compose down -v
        docker compose up -d postgres
        sleep 5
        echo -e "${GREEN}Database reset complete!${NC}"
        ;;
    
    # Show pending changesets (what would be applied)
    status)
        log "Checking changeset status..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            status --verbose
        ;;
    
    # Apply all pending changesets
    update)
        log "Applying changesets..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            update
        echo -e "${GREEN}Update complete!${NC}"
        ;;
    
    # Apply changesets with a tag (for rollback point)
    update-tag)
        TAG="${2:-$(date +%Y%m%d_%H%M%S)}"
        log "Applying changesets with tag: ${TAG}..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            update --tag="$TAG"
        echo -e "${GREEN}Update complete! Rollback tag: ${TAG}${NC}"
        ;;
    
    # Rollback to a specific tag
    rollback)
        if [[ -z "${2:-}" ]]; then
            echo "Usage: $0 rollback <tag>"
            echo "Example: $0 rollback 20240201_120000"
            exit 1
        fi
        log "Rolling back to tag: $2..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            rollback --tag="$2"
        echo -e "${GREEN}Rollback complete!${NC}"
        ;;
    
    # Rollback last N changesets
    rollback-count)
        COUNT="${2:-1}"
        log "Rolling back ${COUNT} changeset(s)..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            rollback-count --count="$COUNT"
        echo -e "${GREEN}Rollback complete!${NC}"
        ;;
    
    # Generate SQL for pending changes (preview without applying)
    update-sql)
        log "Generating SQL for pending changes..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            update-sql
        ;;
    
    # Show history of applied changesets
    history)
        log "Showing changelog history..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            history
        ;;
    
    # Validate changelog files
    validate)
        log "Validating changelogs..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            validate
        echo -e "${GREEN}Validation passed!${NC}"
        ;;
    
    # Show database diff (compare to changelog)
    diff)
        log "Showing database diff..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            diff-changelog \
            --changelog-file=changelogs/diff_output.xml
        ;;
    
    # Clear all checksums (use after modifying existing changesets - use with caution!)
    clear-checksums)
        log "Clearing checksums..."
        docker compose run --rm liquibase \
            --defaults-file=/liquibase/changelog/liquibase.properties \
            clear-checksums
        echo -e "${GREEN}Checksums cleared!${NC}"
        ;;
    
    # Connect to database
    psql)
        log "Connecting to PostgreSQL..."
        docker compose exec postgres psql -U admin -d fleetdb
        ;;
    
    # Show all tags
    tags)
        log "Showing applied tags..."
        docker compose exec postgres psql -U admin -d fleetdb -c \
            "SELECT DISTINCT tag, dateexecuted FROM databasechangelog WHERE tag IS NOT NULL ORDER BY dateexecuted DESC;"
        ;;
    
    # Show help
    help|*)
        echo "Liquibase Helper Commands"
        echo "========================="
        echo ""
        echo "Database Management:"
        echo "  start-db        Start PostgreSQL container"
        echo "  stop            Stop all containers"
        echo "  reset-db        Reset database (delete data and recreate)"
        echo "  psql            Connect to database with psql"
        echo ""
        echo "Liquibase Operations:"
        echo "  status          Show pending changesets"
        echo "  update          Apply all pending changesets"
        echo "  update-tag [tag] Apply changesets with rollback tag"
        echo "  update-sql      Preview SQL without applying"
        echo "  validate        Validate changelog files"
        echo "  history         Show applied changeset history"
        echo "  tags            Show all applied tags"
        echo ""
        echo "Rollback:"
        echo "  rollback <tag>      Rollback to specific tag"
        echo "  rollback-count [n]  Rollback last N changesets (default: 1)"
        echo ""
        echo "Advanced:"
        echo "  diff            Generate diff between DB and changelog"
        echo "  clear-checksums Clear all checksums (use with caution)"
        echo ""
        echo "Examples:"
        echo "  $0 start-db          # Start the database"
        echo "  $0 status            # Check what needs to be applied"
        echo "  $0 update            # Apply changes"
        echo "  $0 rollback-count 2  # Undo last 2 changes"
        ;;
esac
