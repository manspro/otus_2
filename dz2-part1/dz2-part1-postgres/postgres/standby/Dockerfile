FROM postgres:15

# Set environment variables
ENV POSTGRES_DB=testdb
ENV POSTGRES_USER=postgres
ENV POSTGRES_PASSWORD=postgres
ENV PGUSER=postgres
ENV MASTER_HOST=postgres-master
ENV REPLICATION_USER=replicator
ENV REPLICATION_PASSWORD=replicator_password

# Copy configuration files
COPY postgresql.conf /etc/postgresql/postgresql.conf
COPY setup-standby.sh /docker-entrypoint-initdb.d/
COPY start-standby.sh /usr/local/bin/

# Set proper permissions
RUN chmod +x /docker-entrypoint-initdb.d/setup-standby.sh
RUN chmod +x /usr/local/bin/start-standby.sh

# Override entrypoint for standby setup
ENTRYPOINT ["/usr/local/bin/start-standby.sh"]
