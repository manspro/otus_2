#!/bin/bash

echo "Демонстрация PostgreSQL Master-Standby репликации и фейловера"
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

# Function to check database status
check_db_status() {
    local host=$1
    local port=$2
    local label=$3
    
    result=$(docker exec -it haproxy psql -h $host -p $port -U postgres -d testdb -c "SELECT pg_is_in_recovery(), COUNT(*) FROM test_data;" -t 2>/dev/null)
    if [ $? -eq 0 ]; then
        is_standby=$(echo "$result" | head -1 | awk '{print $1}' | tr -d ' ')
        record_count=$(echo "$result" | head -1 | awk '{print $3}' | tr -d ' ')
        
        if [ "$is_standby" = "f" ]; then
            role="MASTER"
            color=$GREEN
        else
            role="STANDBY"
            color=$BLUE
        fi
        
        print_status $color "  $label: $role (Records: $record_count)"
    else
        print_status $RED "  $label: НЕДОСТУПЕН"
    fi
}

# Function to send requests and show backend responses
send_requests() {
    local count=$1
    local label=$2
    print_status $YELLOW "[$label] Отправляем $count запросов..."
    
    for i in $(seq 1 $count); do
        response=$(curl -s http://localhost:8080/data 2>/dev/null)
        if [ $? -eq 0 ]; then
            backend_id=$(echo $response | grep -o '"backend_id":"[^"]*"' | cut -d'"' -f4)
            postgres_ip=$(echo $response | grep -o '"postgres_ip":"[^"]*"' | cut -d'"' -f4)
            echo "  Запрос $i: $backend_id -> PostgreSQL $postgres_ip"
        else
            print_status $RED "  Запрос $i: ОШИБКА"
        fi
        sleep 0.5
    done
    echo ""
}

# Function to insert test data
insert_test_data() {
    local message=$1
    print_status $BLUE "Добавляем тестовые данные: $message"
    
    docker exec -it postgres-master psql -U postgres -d testdb -c \
        "INSERT INTO test_data (server_name, data) VALUES ('postgres-master', '$message');" 2>/dev/null
    
    sleep 2  # Wait for replication
}

# Function to show replication status
show_replication_status() {
    print_status $YELLOW "Статус репликации"
    
    print_status $BLUE "Проверяем статус баз данных:"
    check_db_status "postgres-master" 5432 "Master"
    check_db_status "postgres-standby" 5432 "Standby"
    
    print_status $BLUE "Статус репликации на мастере:"
    docker exec -it postgres-master psql -U postgres -d testdb -c \
        "SELECT client_addr, state, sync_state FROM pg_stat_replication;" 2>/dev/null || print_status $RED "Ошибка получения статуса репликации"
    
    echo ""
}

# Function to show failover logs
show_failover_logs() {
    print_status $YELLOW "Логи фейловера"
    
    if [ -f "./failover/logs/failover_events.json" ]; then
        echo "Последние события фейловера:"
        tail -5 ./failover/logs/failover_events.json 2>/dev/null || echo "Нет событий фейловера"
    else
        echo "Файл логов фейловера не найден"
    fi
    echo ""
}

echo "Проверяем готовность системы..."
sleep 5

print_status $GREEN "1. ПРОВЕРКА НАЧАЛЬНОГО СОСТОЯНИЯ РЕПЛИКАЦИИ"
show_replication_status

print_status $GREEN "2. ТЕСТИРОВАНИЕ РЕПЛИКАЦИИ ДАННЫХ"
insert_test_data "Test before failover - $(date)"
show_replication_status

print_status $GREEN "3. НОРМАЛЬНАЯ РАБОТА - проверяем балансировку"
send_requests 6 "НОРМА"

print_status $GREEN "4. ИМИТАЦИЯ ОТКАЗА МАСТЕРА"
print_status $RED "Останавливаем postgres-master..."
docker kill postgres-master
sleep 3

print_status $YELLOW "Ждем автоматического фейловера (30 секунд)..."
sleep 30

print_status $BLUE "Проверяем статус после фейловера:"
show_replication_status
show_failover_logs

print_status $YELLOW "Тестируем работу после фейловера:"
send_requests 6 "ПОСЛЕ ФЕЙЛОВЕРА"

print_status $GREEN "5. ВОССТАНОВЛЕНИЕ МАСТЕРА"
print_status $BLUE "Восстанавливаем postgres-master..."
docker compose restart postgres-master
print_status $YELLOW "Ждем восстановления соединения (20 секунд)..."
sleep 20

print_status $BLUE "Финальная проверка системы:"
show_replication_status
send_requests 6 "ВОССТАНОВЛЕНИЕ"

print_status $GREEN "Демонстрация завершена"
print_status $YELLOW "Для просмотра подробных логов:"
echo "  - Логи фейловера: ./failover/logs/failover.log"
echo "  - События фейловера: ./failover/logs/failover_events.json"
echo "  - Метрики системы: ./failover/logs/metrics.json"
