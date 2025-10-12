#!/bin/bash
set -e

echo "Setting up PostgreSQL standby server..."

# Wait for master to be ready
echo "Waiting for master server to be ready..."
until pg_isready -h $MASTER_HOST -p 5432 -U $POSTGRES_USER; do
  echo "Master not ready, waiting..."
  sleep 2
done

echo "Master is ready, creating base backup..."

# Remove existing data directory
rm -rf /var/lib/postgresql/data/*

# Create base backup from master
PGPASSWORD=$REPLICATION_PASSWORD pg_basebackup \
  -h $MASTER_HOST \
  -D /var/lib/postgresql/data \
  -U $REPLICATION_USER \
  -v -P -W -R

echo "Base backup completed successfully"
