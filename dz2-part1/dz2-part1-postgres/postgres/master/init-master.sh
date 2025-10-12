#!/bin/bash
set -e

# Create replication user
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    CREATE USER replicator WITH REPLICATION ENCRYPTED PASSWORD 'replicator_password';
    GRANT CONNECT ON DATABASE $POSTGRES_DB TO replicator;
EOSQL

# Create test table with data
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    CREATE TABLE IF NOT EXISTS test_data (
        id SERIAL PRIMARY KEY,
        server_name VARCHAR(50),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        data TEXT
    );
    
    INSERT INTO test_data (server_name, data) VALUES 
    ('postgres-master', 'Initial data from master'),
    ('postgres-master', 'Sample record 1'),
    ('postgres-master', 'Sample record 2');
EOSQL

echo "Master database initialized successfully"
