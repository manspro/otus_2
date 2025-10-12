#!/bin/bash
set -e

# Check if this is first run
if [ ! -f /var/lib/postgresql/data/PG_VERSION ]; then
    echo "First run - setting up standby..."
    
    # Wait for master and create backup
    echo "Waiting for master server..."
    until pg_isready -h $MASTER_HOST -p 5432 -U $POSTGRES_USER; do
        echo "Master not ready, waiting..."
        sleep 2
    done
    
    echo "Creating base backup from master..."
    PGPASSWORD=$REPLICATION_PASSWORD pg_basebackup \
        -h $MASTER_HOST \
        -D /var/lib/postgresql/data \
        -U $REPLICATION_USER \
        -v -P -W -R
    
    # Set proper permissions
    chown -R postgres:postgres /var/lib/postgresql/data
    chmod 700 /var/lib/postgresql/data
    
    echo "Standby setup completed"
fi

# Start PostgreSQL
exec docker-entrypoint.sh postgres -c config_file=/etc/postgresql/postgresql.conf
