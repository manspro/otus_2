#!/bin/bash

echo "=== ДЕМОНСТРАЦИЯ ОТКАЗОУСТОЙЧИВОСТИ POSTGRESQL ==="
echo ""

# Функция для отправки запросов
send_requests() {
    local count=$1
    local label=$2
    echo "[$label] Отправляем $count запросов..."
    for i in $(seq 1 $count); do
        response=$(curl -s http://localhost:8080/data 2>/dev/null)
        if [ $? -eq 0 ]; then
            backend_id=$(echo $response | grep -o '"backend_id":"[^"]*"' | cut -d'"' -f4)
            postgres_ip=$(echo $response | grep -o '"postgres_ip":"[^"]*"' | cut -d'"' -f4)
            echo "  Запрос $i: $backend_id -> PostgreSQL $postgres_ip"
        else
            echo "  Запрос $i: ОШИБКА"
        fi
        sleep 0.5
    done
    echo ""
}

echo "1. НОРМАЛЬНАЯ РАБОТА - проверяем балансировку"
send_requests 6 "НОРМА"

echo "2. ИМИТАЦИЯ ОТКАЗА postgres-slave1"
echo "Останавливаем postgres-slave1..."
docker kill postgres-slave1
sleep 2

echo "Проверяем работу с одной репликой:"
send_requests 6 "ОТКАЗ"

echo "3. ВОССТАНОВЛЕНИЕ postgres-slave1"
echo "Восстанавливаем postgres-slave1..."
docker compose restart postgres-slave1
echo "Ждем восстановления соединения..."
sleep 5

echo "Проверяем восстановление балансировки:"
send_requests 6 "ВОССТАНОВЛЕНИЕ"

echo "=== ДЕМОНСТРАЦИЯ ЗАВЕРШЕНА ==="
