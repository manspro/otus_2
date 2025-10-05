# Вывод консоли - демонстрация отказоустойчивости

## Команда запуска
```bash
./load-test/demo_failover.sh
```

## Полный вывод консоли

```
=== ДЕМОНСТРАЦИЯ ОТКАЗОУСТОЙЧИВОСТИ POSTGRESQL ===

1. НОРМАЛЬНАЯ РАБОТА - проверяем балансировку
[НОРМА] Отправляем 6 запросов...
  Запрос 1: backend2 -> PostgreSQL 172.21.0.2
  Запрос 2: backend1 -> PostgreSQL 172.21.0.3
  Запрос 3: backend2 -> PostgreSQL 172.21.0.2
  Запрос 4: backend1 -> PostgreSQL 172.21.0.3
  Запрос 5: backend2 -> PostgreSQL 172.21.0.2
  Запрос 6: backend1 -> PostgreSQL 172.21.0.3

2. ИМИТАЦИЯ ОТКАЗА postgres-slave1
Останавливаем postgres-slave1...
postgres-slave1
Проверяем работу с одной репликой:
[ОТКАЗ] Отправляем 6 запросов...
  Запрос 1: backend2 -> PostgreSQL 172.21.0.2
  Запрос 2: backend1 -> PostgreSQL 172.21.0.2
  Запрос 3: backend2 -> PostgreSQL 172.21.0.2
  Запрос 4: backend1 -> PostgreSQL 172.21.0.2
  Запрос 5: backend2 -> PostgreSQL 172.21.0.2
  Запрос 6: backend1 -> PostgreSQL 172.21.0.2

3. ВОССТАНОВЛЕНИЕ postgres-slave1
Восстанавливаем postgres-slave1...
time="2025-10-05T19:57:50+03:00" level=warning msg="/Users/mansurmahmutov/Desktop/otus-higload/otus_2/dz2-part1/dz2-part1-postgres/docker-compose.yml: the attribute `version` is obsolete, it will be ignored, please remove it to avoid potential confusion"
 Container postgres-slave1  Restarting
 Container postgres-slave1  Started
Ждем восстановления соединения...
Проверяем восстановление балансировки:
[ВОССТАНОВЛЕНИЕ] Отправляем 6 запросов...
  Запрос 1: backend2 -> PostgreSQL 172.21.0.2
  Запрос 2: backend1 -> PostgreSQL 172.21.0.3
  Запрос 3: backend2 -> PostgreSQL 172.21.0.2
  Запрос 4: backend1 -> PostgreSQL 172.21.0.3
  Запрос 5: backend2 -> PostgreSQL 172.21.0.2
  Запрос 6: backend1 -> PostgreSQL 172.21.0.3

=== ДЕМОНСТРАЦИЯ ЗАВЕРШЕНА ===
```
