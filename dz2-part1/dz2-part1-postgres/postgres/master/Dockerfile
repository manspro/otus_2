FROM postgres:15

# Set environment variables
ENV POSTGRES_DB=testdb
ENV POSTGRES_USER=postgres
ENV POSTGRES_PASSWORD=postgres
ENV POSTGRES_REPLICATION_USER=replicator
ENV POSTGRES_REPLICATION_PASSWORD=replicator_password

# Copy initialization scripts
COPY init-master.sh /docker-entrypoint-initdb.d/
COPY postgresql.conf /etc/postgresql/postgresql.conf
COPY pg_hba.conf /etc/postgresql/pg_hba.conf

# Set proper permissions
RUN chmod +x /docker-entrypoint-initdb.d/init-master.sh

# Override default config
CMD ["postgres", "-c", "config_file=/etc/postgresql/postgresql.conf"]
