# Liquibase PostgreSQL Fleet Management

A complete setup for managing schema changes across multiple PostgreSQL databases using Liquibase.

## Quick Start

```bash
# 1. Start the local test database
./liquibase/scripts/lb.sh start-db

# 2. Check pending changes
./liquibase/scripts/lb.sh status

# 3. Apply changes
./liquibase/scripts/lb.sh update

# 4. Connect and verify
./liquibase/scripts/lb.sh psql
```

## Project Structure

```
liquibase-postgres-fleet/
├── docker-compose.yml          # Docker setup for Postgres + Liquibase
├── postgres-init/
│   └── 01-init-schemas.sql     # Initial DB setup (5 schemas, sample data)
├── liquibase/
│   ├── liquibase.properties    # Connection settings
│   ├── changelogs/
│   │   ├── db.changelog-master.xml    # Master changelog
│   │   └── schemas/
│   │       ├── core.changelog.xml
│   │       ├── inventory.changelog.xml
│   │       ├── customers.changelog.xml
│   │       ├── analytics.changelog.xml
│   │       └── audit.changelog.xml
│   └── scripts/
│       ├── lb.sh               # Helper script for common commands
│       ├── fleet-update.sh     # Fleet-scale update script
│       └── databases.txt       # Database connection list
└── reports/                    # Generated reports and logs
```

## Database Schemas

The test database includes 5 schemas:

| Schema | Purpose | Sample Tables |
|--------|---------|---------------|
| `core` | System configuration | config, lookup_types, lookup_values |
| `inventory` | Product management | products, stock_levels, suppliers |
| `customers` | Customer & orders | accounts, addresses, orders |
| `analytics` | Reporting & metrics | daily_metrics, report_definitions |
| `audit` | Change tracking | change_log, login_history |

## Example Changes Included

The changelogs demonstrate common migration patterns:

- **Add columns**: `core.config.last_modified_by`, `core.config.is_encrypted`
- **Create tables**: `core.feature_flags`, `customers.order_items`, `analytics.monthly_aggregates`
- **Add indexes**: Various performance indexes
- **Insert data**: Default feature flags, retention policies
- **Add foreign keys**: Product categories hierarchy, order items

## Local Development Commands

```bash
# Database
./liquibase/scripts/lb.sh start-db      # Start PostgreSQL
./liquibase/scripts/lb.sh stop          # Stop containers
./liquibase/scripts/lb.sh reset-db      # Wipe and recreate DB
./liquibase/scripts/lb.sh psql          # Connect with psql

# Liquibase operations
./liquibase/scripts/lb.sh status        # Show pending changes
./liquibase/scripts/lb.sh update        # Apply all changes
./liquibase/scripts/lb.sh update-sql    # Preview SQL (dry-run)
./liquibase/scripts/lb.sh validate      # Validate changelog syntax
./liquibase/scripts/lb.sh history       # Show what's been applied

# Rollback
./liquibase/scripts/lb.sh update-tag v1.2.0        # Apply with rollback tag
./liquibase/scripts/lb.sh rollback v1.2.0          # Rollback to tag
./liquibase/scripts/lb.sh rollback-count 2         # Undo last 2 changesets
```

## Fleet Operations (180+ Databases)

### Setup

1. Create your database list:

```bash
# Edit databases.txt with your fleet
vim liquibase/scripts/databases.txt

# Format: host:port:database:username:password
db-prod-001.internal:5432:appdb:liquibase:secret
db-prod-002.internal:5432:appdb:liquibase:secret
# ... all 180 databases
```

2. Or generate from your infrastructure:

```bash
# From AWS RDS
aws rds describe-db-instances --query 'DBInstances[*].Endpoint.Address' | \
  jq -r '.[]' | while read host; do
    echo "${host}:5432:fleetdb:liquibase_user:${DB_PASSWORD}"
  done > databases.txt

# From Kubernetes secrets
kubectl get secrets -l app=postgres -o json | \
  jq -r '.items[] | "\(.data.host | @base64d):\(.data.port | @base64d):\(.data.database | @base64d)"' \
  > databases.txt
```

### Running Fleet Updates

```bash
cd liquibase/scripts

# Dry-run first (see what would happen)
./fleet-update.sh --dry-run

# Check status across all databases
./fleet-update.sh --status

# Apply updates (10 parallel by default)
./fleet-update.sh

# Apply with rollback tag
./fleet-update.sh --tag release-2024-02-15

# More parallelism for faster execution
./fleet-update.sh --parallel 20

# Rollback entire fleet to a tag
./fleet-update.sh --rollback release-2024-02-01
```

### Fleet Script Options

```
-f, --file FILE       Database list file (default: databases.txt)
-c, --command CMD     Liquibase command (default: update)
-p, --parallel N      Max parallel jobs (default: 10)
-d, --dry-run         Show what would be done
-t, --tag TAG         Create rollback tag
-r, --rollback TAG    Rollback to tag
-s, --status          Check status only
-v, --verbose         Verbose output
```

### Reports

After each run, find reports in `reports/`:

```
reports/
├── fleet_update_20240215_143022.json   # JSON summary
└── logs_20240215_143022/
    ├── db_001.log                       # Individual DB logs
    ├── db_002.log
    └── ...
```

The JSON report includes:
- Overall success/failure counts
- Per-database status and timing
- Error messages for failures
- Changeset counts

## Adding New Changes

### 1. Choose the Right Schema Changelog

Edit the appropriate file in `liquibase/changelogs/schemas/`:

```
core.changelog.xml      - System/config changes
inventory.changelog.xml - Product/stock changes
customers.changelog.xml - Customer/order changes
analytics.changelog.xml - Reporting changes
audit.changelog.xml     - Audit/logging changes
```

### 2. Create a New Changeset

```xml
<changeSet id="20240301-001" author="your-name">
    <comment>Brief description of what this change does</comment>
    
    <!-- Your change here -->
    <addColumn schemaName="inventory" tableName="products">
        <column name="weight_kg" type="DECIMAL(10,2)"/>
    </addColumn>
    
    <!-- Always include rollback! -->
    <rollback>
        <dropColumn schemaName="inventory" tableName="products" columnName="weight_kg"/>
    </rollback>
</changeSet>
```

### 3. Naming Convention

- **id**: `YYYYMMDD-NNN` (date + sequence number)
- **author**: Your name or team name
- Keep IDs unique across all changelog files

### 4. Test Locally First

```bash
# Validate syntax
./liquibase/scripts/lb.sh validate

# Preview SQL
./liquibase/scripts/lb.sh update-sql

# Apply to local DB
./liquibase/scripts/lb.sh update

# Verify
./liquibase/scripts/lb.sh psql
\d inventory.products
```

## Best Practices

### DO:
- ✅ Always include `<rollback>` for every changeset
- ✅ Test changes locally before fleet deployment
- ✅ Use `--dry-run` before real fleet updates
- ✅ Create rollback tags before major releases
- ✅ Add `<comment>` explaining the change
- ✅ Make changes backward-compatible when possible

### DON'T:
- ❌ Modify changesets that have already been applied
- ❌ Delete changesets from the changelog
- ❌ Use the same changeset ID twice
- ❌ Apply destructive changes without testing rollback

### Safe Migration Patterns

```xml
<!-- Adding nullable column (safe) -->
<addColumn>
    <column name="new_col" type="VARCHAR(100)"/>
</addColumn>

<!-- Adding NOT NULL with default (safe) -->
<addColumn>
    <column name="status" type="VARCHAR(20)" defaultValue="active">
        <constraints nullable="false"/>
    </column>
</addColumn>

<!-- Renaming column (use caution - may break queries) -->
<renameColumn oldColumnName="old_name" newColumnName="new_name" 
              schemaName="core" tableName="config"/>
```

## Troubleshooting

### Checksum Errors

If you see "Checksum validation failed":

```bash
# Option 1: Clear checksums (use with caution!)
./liquibase/scripts/lb.sh clear-checksums

# Option 2: Add validCheckSum to the changeset
<changeSet id="xxx" author="xxx">
    <validCheckSum>ANY</validCheckSum>
    ...
</changeSet>
```

### Locked Database

```bash
# Check for locks
docker compose exec postgres psql -U admin -d fleetdb -c \
  "SELECT * FROM databasechangeloglock;"

# Force unlock
docker compose run --rm liquibase \
  --defaults-file=/liquibase/changelog/liquibase.properties \
  release-locks
```

### Connection Issues

```bash
# Test connectivity
docker compose exec postgres pg_isready -U admin -d fleetdb

# Check logs
docker compose logs postgres
```

## Migration from Your Current Bash + psql Approach

Your current workflow:
```bash
for db in $DB_LIST; do
    psql -h $db -f feature1.sql
    psql -h $db -f feature2.sql
    # ... all the DDL files
done
```

New Liquibase workflow:
```bash
# One command, handles everything
./liquibase/scripts/fleet-update.sh
```

Benefits:
- **Idempotent**: Run multiple times safely
- **Tracked**: See what's been applied to each DB
- **Rollback**: Undo changes if needed
- **Parallel**: Faster execution across fleet
- **Reporting**: JSON reports with success/failure details
- **Error handling**: Clear per-database error messages

## Next Steps

1. **Import your existing DDL**: Convert your SQL files to Liquibase changesets
2. **Baseline existing databases**: Run `liquibase changelog-sync` to mark current state
3. **Validate changelogs**: Run in dry-run mode against test DBs
4. **Roll out gradually**: Start with a few DBs, then expand
