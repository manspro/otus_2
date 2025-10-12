#!/bin/bash

echo "=== Сбор логов и метрик нагрузки ==="
echo "Время: $(date)"
echo ""

# Create metrics directory
mkdir -p ./metrics_output

# Function to collect container stats
collect_container_stats() {
    local container=$1
    local output_file="./metrics_output/${container}_stats.json"
    
    echo "Собираем статистику для $container..."
    docker stats --no-stream --format "table {{.Container}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.BlockIO}}" $container > "./metrics_output/${container}_stats.txt" 2>/dev/null
    docker inspect $container > "./metrics_output/${container}_inspect.json" 2>/dev/null
}

# Function to collect database metrics
collect_db_metrics() {
    local container=$1
    local output_file="./metrics_output/${container}_db_metrics.txt"
    
    echo "Собираем метрики БД для $container..."
    
    # Connection stats
    docker exec $container psql -U postgres -d testdb -c \
        "SELECT count(*) as active_connections FROM pg_stat_activity WHERE state = 'active';" \
        > "$output_file" 2>/dev/null
    
    # Database size
    docker exec $container psql -U postgres -d testdb -c \
        "SELECT pg_size_pretty(pg_database_size('testdb')) as db_size;" \
        >> "$output_file" 2>/dev/null
    
    # Replication lag (if standby)
    docker exec $container psql -U postgres -d testdb -c \
        "SELECT CASE WHEN pg_is_in_recovery() THEN EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp())) ELSE 0 END as replication_lag_seconds;" \
        >> "$output_file" 2>/dev/null
}

# Function to collect HAProxy stats
collect_haproxy_stats() {
    echo "Собираем статистику HAProxy..."
    
    # HAProxy stats via socket (if available)
    docker exec haproxy cat /proc/net/sockstat > "./metrics_output/haproxy_sockstat.txt" 2>/dev/null
    
    # Connection stats
    docker exec haproxy netstat -an | grep :5432 > "./metrics_output/haproxy_connections.txt" 2>/dev/null
}

# Function to run load test and collect metrics
run_load_test_with_metrics() {
    echo "Запуск нагрузочного теста с метриками"
    
    # Before load test
    echo "1. Сбор метрик ДО нагрузки..."
    collect_container_stats "postgres-master"
    collect_container_stats "postgres-standby" 
    collect_container_stats "haproxy"
    collect_db_metrics "postgres-master"
    collect_db_metrics "postgres-standby"
    collect_haproxy_stats
    
    # Start continuous monitoring in background
    echo "2. Запуск непрерывного мониторинга..."
    (
        while true; do
            echo "$(date): Collecting metrics..." >> "./metrics_output/monitoring.log"
            docker stats --no-stream --format "{{.Container}}: CPU={{.CPUPerc}} MEM={{.MemUsage}}" \
                postgres-master postgres-standby haproxy >> "./metrics_output/continuous_stats.log" 2>/dev/null
            sleep 5
        done
    ) &
    MONITOR_PID=$!
    
    # Run load test
    echo "3. Запуск нагрузочного теста..."
    for i in {1..20}; do
        curl -s http://localhost:8080/data >> "./metrics_output/load_test_responses.json"
        echo "" >> "./metrics_output/load_test_responses.json"
        sleep 1
    done
    
    # Simulate failover and collect metrics
    echo "4. Имитация фейловера..."
    echo "$(date): Starting failover simulation" >> "./metrics_output/failover_timeline.log"
    
    docker kill postgres-master
    echo "$(date): Master killed" >> "./metrics_output/failover_timeline.log"
    
    # Continue load test during failover
    echo "5. Продолжение нагрузки во время фейловера..."
    for i in {1..30}; do
        response=$(curl -s http://localhost:8080/data 2>/dev/null)
        if [ $? -eq 0 ]; then
            echo "$(date): SUCCESS - $response" >> "./metrics_output/failover_responses.log"
        else
            echo "$(date): FAILED" >> "./metrics_output/failover_responses.log"
        fi
        sleep 2
    done
    
    # After failover metrics
    echo "6. Сбор метрик ПОСЛЕ фейловера..."
    collect_container_stats "postgres-standby"
    collect_container_stats "haproxy"
    collect_db_metrics "postgres-standby"
    collect_haproxy_stats
    
    echo "$(date): Failover test completed" >> "./metrics_output/failover_timeline.log"
    
    # Restart master
    echo "7. Восстановление мастера..."
    docker compose restart postgres-master
    echo "$(date): Master restarted" >> "./metrics_output/failover_timeline.log"
    
    sleep 20
    
    # Final metrics
    echo "8. Финальные метрики..."
    collect_container_stats "postgres-master"
    collect_container_stats "postgres-standby"
    collect_db_metrics "postgres-master"
    collect_db_metrics "postgres-standby"
    
    # Stop monitoring
    kill $MONITOR_PID 2>/dev/null
    
    echo "$(date): Test completed" >> "./metrics_output/failover_timeline.log"
}

# Function to generate summary report
generate_report() {
    echo "=== ГЕНЕРАЦИЯ ОТЧЕТА ==="
    
    cat > "./metrics_output/SUMMARY_REPORT.md" << EOF
# Отчет о тестировании отказоустойчивости PostgreSQL

## Время проведения теста
$(date)

## Собранные метрики

### 1. Статистика контейнеров
- \`postgres-master_stats.txt\` - Статистика мастер БД
- \`postgres-standby_stats.txt\` - Статистика standby БД  
- \`haproxy_stats.txt\` - Статистика HAProxy
- \`continuous_stats.log\` - Непрерывный мониторинг ресурсов

### 2. Метрики базы данных
- \`postgres-master_db_metrics.txt\` - Метрики мастер БД
- \`postgres-standby_db_metrics.txt\` - Метрики standby БД

### 3. Логи фейловера
- \`failover_timeline.log\` - Временная шкала событий фейловера
- \`failover_responses.log\` - Ответы приложения во время фейловера
- \`load_test_responses.json\` - Ответы нагрузочного теста

### 4. Сетевые метрики
- \`haproxy_connections.txt\` - Соединения HAProxy
- \`haproxy_sockstat.txt\` - Статистика сокетов

## Ключевые выводы

### Время фейловера
Анализ \`failover_timeline.log\` показывает время переключения между событиями.

### Доступность во время фейловера  
Анализ \`failover_responses.log\` показывает процент успешных запросов во время фейловера.

### Нагрузка на ресурсы
Анализ \`continuous_stats.log\` показывает использование CPU и памяти до/во время/после фейловера.

EOF

    echo "Отчет сохранен в ./metrics_output/SUMMARY_REPORT.md"
}

# Main execution
echo "Начинаем сбор метрик и тестирование..."

# Check if system is running
if ! docker ps | grep -q postgres-master; then
    echo "Система не запущена. Запускаем..."
    docker compose up -d
    sleep 30
fi

# Run the comprehensive test
run_load_test_with_metrics

# Generate report
generate_report

echo ""
echo "Сбор метрик завершен"
echo "Результаты сохранены в директории: ./metrics_output/"
echo ""
echo "Основные файлы:"
echo "  - SUMMARY_REPORT.md - Сводный отчет"
echo "  - failover_timeline.log - Временная шкала фейловера"
echo "  - continuous_stats.log - Непрерывный мониторинг ресурсов"
echo "  - failover_responses.log - Ответы во время фейловера"
echo ""
echo "Для просмотра отчета: cat ./metrics_output/SUMMARY_REPORT.md"
