#!/usr/bin/env python3
"""
PostgreSQL Failover Manager
Monitors master database and performs automatic failover to standby when needed.
"""

import os
import time
import logging
import docker
import psycopg2
from datetime import datetime
import subprocess
import json

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('/app/logs/failover.log'),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger(__name__)

class FailoverManager:
    def __init__(self):
        self.docker_client = docker.from_env()
        self.master_container = os.getenv('MASTER_CONTAINER', 'postgres-master')
        self.standby_container = os.getenv('STANDBY_CONTAINER', 'postgres-standby')
        self.haproxy_container = os.getenv('HAPROXY_CONTAINER', 'haproxy')
        
        self.master_host = 'postgres-master'
        self.standby_host = 'postgres-standby'
        self.db_name = 'testdb'
        self.db_user = 'postgres'
        self.db_password = 'postgres'
        
        self.current_master = self.master_host
        self.failover_count = 0
        self.check_interval = 10  # seconds
        
        logger.info("Failover Manager initialized")
        logger.info(f"Master: {self.master_container}, Standby: {self.standby_container}")

    def check_database_health(self, host, port=5432):
        """Check if database is healthy and accepting connections"""
        try:
            conn = psycopg2.connect(
                host=host,
                port=port,
                database=self.db_name,
                user=self.db_user,
                password=self.db_password,
                connect_timeout=5
            )
            
            # Test with a simple query
            cursor = conn.cursor()
            cursor.execute("SELECT 1")
            result = cursor.fetchone()
            cursor.close()
            conn.close()
            
            return result is not None
            
        except Exception as e:
            logger.warning(f"Database health check failed for {host}: {e}")
            return False

    def check_container_status(self, container_name):
        """Check if container is running"""
        try:
            container = self.docker_client.containers.get(container_name)
            return container.status == 'running'
        except Exception as e:
            logger.error(f"Failed to check container {container_name}: {e}")
            return False

    def promote_standby_to_master(self):
        """Promote standby to master"""
        try:
            logger.info("Starting failover: promoting standby to master")
            
            # Get standby container
            standby_container = self.docker_client.containers.get(self.standby_container)
            
            # Promote standby by touching recovery.signal file removal
            promote_cmd = [
                'bash', '-c', 
                'su - postgres -c "pg_ctl promote -D /var/lib/postgresql/data"'
            ]
            
            result = standby_container.exec_run(promote_cmd)
            
            if result.exit_code == 0:
                logger.info("Standby promoted to master successfully")
                self.current_master = self.standby_host
                self.failover_count += 1
                
                # Log failover event
                self.log_failover_event("FAILOVER", f"Promoted {self.standby_container} to master")
                
                # Update HAProxy configuration if needed
                self.update_haproxy_config()
                
                return True
            else:
                logger.error(f"Failed to promote standby: {result.output}")
                return False
                
        except Exception as e:
            logger.error(f"Error during failover: {e}")
            return False

    def update_haproxy_config(self):
        """Update HAProxy configuration to reflect new master"""
        try:
            logger.info("Updating HAProxy configuration")
            
            # For simplicity, we'll restart HAProxy to pick up the new master
            # In production, you'd use HAProxy's runtime API
            haproxy_container = self.docker_client.containers.get(self.haproxy_container)
            haproxy_container.restart()
            
            logger.info("HAProxy restarted successfully")
            
        except Exception as e:
            logger.error(f"Failed to update HAProxy: {e}")

    def log_failover_event(self, event_type, message):
        """Log failover events to a structured log"""
        event = {
            'timestamp': datetime.now().isoformat(),
            'event_type': event_type,
            'message': message,
            'current_master': self.current_master,
            'failover_count': self.failover_count
        }
        
        try:
            with open('/app/logs/failover_events.json', 'a') as f:
                f.write(json.dumps(event) + '\n')
        except Exception as e:
            logger.error(f"Failed to log event: {e}")

    def collect_metrics(self):
        """Collect system metrics during failover"""
        try:
            # Get container stats
            master_stats = None
            standby_stats = None
            
            try:
                master_container = self.docker_client.containers.get(self.master_container)
                master_stats = master_container.stats(stream=False)
            except:
                pass
                
            try:
                standby_container = self.docker_client.containers.get(self.standby_container)
                standby_stats = standby_container.stats(stream=False)
            except:
                pass
            
            metrics = {
                'timestamp': datetime.now().isoformat(),
                'master_stats': master_stats,
                'standby_stats': standby_stats,
                'current_master': self.current_master
            }
            
            with open('/app/logs/metrics.json', 'a') as f:
                f.write(json.dumps(metrics, default=str) + '\n')
                
        except Exception as e:
            logger.error(f"Failed to collect metrics: {e}")

    def monitor_and_failover(self):
        """Main monitoring loop"""
        logger.info("Starting database monitoring...")
        
        consecutive_failures = 0
        max_failures = 3  # Failover after 3 consecutive failures
        
        while True:
            try:
                # Collect metrics
                self.collect_metrics()
                
                # Check current master health
                master_healthy = self.check_database_health(self.current_master)
                master_container_running = self.check_container_status(
                    self.master_container if self.current_master == self.master_host 
                    else self.standby_container
                )
                
                if master_healthy and master_container_running:
                    consecutive_failures = 0
                    logger.debug(f"Master {self.current_master} is healthy")
                else:
                    consecutive_failures += 1
                    logger.warning(
                        f"Master {self.current_master} health check failed "
                        f"({consecutive_failures}/{max_failures})"
                    )
                    
                    if consecutive_failures >= max_failures:
                        logger.error(f"Master {self.current_master} is down, initiating failover")
                        
                        # Only failover if we're currently using the original master
                        if self.current_master == self.master_host:
                            # Check if standby is healthy
                            standby_healthy = self.check_database_health(self.standby_host)
                            standby_running = self.check_container_status(self.standby_container)
                            
                            if standby_healthy and standby_running:
                                if self.promote_standby_to_master():
                                    logger.info("Failover completed successfully")
                                    consecutive_failures = 0
                                else:
                                    logger.error("Failover failed")
                            else:
                                logger.error("Standby is not healthy, cannot failover")
                        else:
                            logger.warning("Already failed over, manual intervention required")
                
                time.sleep(self.check_interval)
                
            except KeyboardInterrupt:
                logger.info("Monitoring stopped by user")
                break
            except Exception as e:
                logger.error(f"Error in monitoring loop: {e}")
                time.sleep(self.check_interval)

if __name__ == "__main__":
    manager = FailoverManager()
    manager.monitor_and_failover()
