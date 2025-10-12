#!/usr/bin/env python3
"""
Database Monitor - Simple monitoring script for manual testing
"""

import psycopg2
import time
import sys
from datetime import datetime

def check_database(host, port, dbname, user, password):
    """Check database connection and get basic info"""
    try:
        conn = psycopg2.connect(
            host=host,
            port=port,
            database=dbname,
            user=user,
            password=password,
            connect_timeout=5
        )
        
        cursor = conn.cursor()
        
        # Check if this is master or standby
        cursor.execute("SELECT pg_is_in_recovery();")
        is_standby = cursor.fetchone()[0]
        
        # Get server info
        cursor.execute("SELECT inet_server_addr(), inet_server_port();")
        server_info = cursor.fetchone()
        
        # Get some test data
        cursor.execute("SELECT COUNT(*) FROM test_data;")
        record_count = cursor.fetchone()[0]
        
        cursor.close()
        conn.close()
        
        return {
            'status': 'healthy',
            'is_standby': is_standby,
            'server_addr': server_info[0],
            'server_port': server_info[1],
            'record_count': record_count,
            'role': 'standby' if is_standby else 'master'
        }
        
    except Exception as e:
        return {
            'status': 'error',
            'error': str(e)
        }

def main():
    hosts = [
        ('postgres-master', 5432),
        ('postgres-standby', 5432),
        ('haproxy', 5432)  # Through load balancer
    ]
    
    print("=== PostgreSQL Replication Monitor ===")
    print(f"Started at: {datetime.now()}")
    print()
    
    while True:
        try:
            print(f"--- Check at {datetime.now().strftime('%H:%M:%S')} ---")
            
            for host, port in hosts:
                result = check_database(host, port, 'testdb', 'postgres', 'postgres')
                
                if result['status'] == 'healthy':
                    print(f"{host}:{port} - {result['role'].upper()} - Records: {result['record_count']}")
                else:
                    print(f"{host}:{port} - ERROR: {result['error']}")
            
            print()
            time.sleep(5)
            
        except KeyboardInterrupt:
            print("\nMonitoring stopped")
            break
        except Exception as e:
            print(f"Monitor error: {e}")
            time.sleep(5)

if __name__ == "__main__":
    main()
