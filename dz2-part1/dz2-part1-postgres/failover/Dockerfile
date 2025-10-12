FROM python:3.11-slim

# Install required packages
RUN apt-get update && apt-get install -y \
    postgresql-client \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Install Python packages
RUN pip install docker psycopg2-binary

# Create app directory
WORKDIR /app

# Copy application files
COPY failover_manager.py .
COPY monitor.py .
COPY requirements.txt .

# Install Python dependencies
RUN pip install -r requirements.txt

# Create logs directory
RUN mkdir -p logs

# Set executable permissions
RUN chmod +x failover_manager.py monitor.py

CMD ["python", "failover_manager.py"]
