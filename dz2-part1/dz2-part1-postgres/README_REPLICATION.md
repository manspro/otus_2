# PostgreSQL Master-Standby Replication с Автоматическим Фейловером

## Что добавлено

Доработал систему, добавив отказоустойчивость на уровне данных:

- PostgreSQL Master-Standby репликация с потоковой синхронизацией
- Автоматический failover manager для мониторинга
- Сбор логов и метрик во время фейловера
- Обновленная конфигурация HAProxy
- Новые скрипты для тестирования репликации

## Архитектура системы

```
┌─────────────────┐    ┌─────────────────┐
│   nginx:8080    │    │ failover-manager│
│   (Load Balancer│    │   (Monitor)     │
│   for backends) │    │                 │
└─────────┬───────┘    └─────────────────┘
          │                      │
          │                      │ monitors
          ▼                      ▼
┌─────────────────┐    ┌─────────────────┐
│   backend1:5000 │    │ postgres-master │◄──┐
│   backend2:5000 │    │    :5433        │   │
└─────────┬───────┘    └─────────┬───────┘   │
          │                      │           │
          │                      │ replicates│
          ▼                      ▼           │
┌─────────────────┐    ┌─────────────────┐   │
│  haproxy:5432   │    │postgres-standby │───┘
│ (DB Load Balancer│    │    :5434        │
│  Master/Standby)│    └─────────────────┘
└─────────────────┘
```

## Компоненты системы

### 1. PostgreSQL Master (postgres-master)
- **Порт**: 5433
- **Роль**: Основная база данных с поддержкой репликации
- **Конфигурация**: Streaming replication, WAL archiving
- **Данные**: Инициализируется с тестовыми данными

### 2. PostgreSQL Standby (postgres-standby)
- **Порт**: 5434  
- **Роль**: Реплика в режиме hot standby
- **Репликация**: Потоковая репликация от мастера
- **Failover**: Может быть промоутнута в мастер

### 3. Failover Manager (failover-manager)
- **Мониторинг**: Проверяет состояние мастера каждые 10 секунд
- **Автофейловер**: При 3 неудачных проверках подряд
- **Логирование**: Структурированные логи событий и метрик
- **Управление**: Автоматическое переключение HAProxy

### 4. HAProxy (обновленный)
- **Конфигурация**: Master-first балансировка
- **Приоритеты**: Master (weight 100), Standby (weight 50, backup)
- **Мониторинг**: PostgreSQL health checks
- **Статистика**: Веб-интерфейс на /stats

## Быстрый запуск

### 1. Запуск системы
```bash
# Сборка и запуск всех сервисов
docker compose up --build -d

# Проверка статуса
docker compose ps
```

### 2. Проверка репликации
```bash
# Запуск монитора репликации
docker exec -it failover-manager python monitor.py

# Или проверка через веб-интерфейс
curl http://localhost:8080/data
```

### 3. Тестирование фейловера
```bash
# Запуск полного теста репликации и фейловера
./load-test/demo_replication_failover.sh
```

## Детальное тестирование

### Сценарий 1: Проверка репликации
```bash
# 1. Подключение к мастеру и добавление данных
docker exec -it postgres-master psql -U postgres -d testdb -c \
  "INSERT INTO test_data (server_name, data) VALUES ('test', 'replication test');"

# 2. Проверка данных на standby (должны появиться автоматически)
docker exec -it postgres-standby psql -U postgres -d testdb -c \
  "SELECT * FROM test_data ORDER BY created_at DESC LIMIT 5;"
```

### Сценарий 2: Ручной фейловер
```bash
# 1. Остановка мастера
docker kill postgres-master

# 2. Ожидание автоматического фейловера (30 секунд)
# Мониторинг в логах:
docker logs -f failover-manager

# 3. Проверка работы через standby
curl http://localhost:8080/data
```

### Сценарий 3: Восстановление мастера
```bash
# 1. Перезапуск мастера
docker compose restart postgres-master

# 2. Проверка статуса системы
./load-test/demo_replication_failover.sh
```

## Мониторинг и логи

### Логи фейловера
```bash
# Основные логи failover manager
tail -f ./failover/logs/failover.log

# События фейловера (JSON)
tail -f ./failover/logs/failover_events.json

# Метрики системы
tail -f ./failover/logs/metrics.json
```

### HAProxy статистика
- **URL**: http://localhost:5432/stats
- **Мониторинг**: Состояние backend серверов
- **Метрики**: Количество соединений, ошибки, время ответа

### Проверка репликации
```bash
# Статус репликации на мастере
docker exec postgres-master psql -U postgres -d testdb -c \
  "SELECT client_addr, state, sync_state FROM pg_stat_replication;"

# Проверка lag репликации
docker exec postgres-standby psql -U postgres -d testdb -c \
  "SELECT EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp()));"
```

## Конфигурационные файлы

### PostgreSQL Master
- `postgres/master/postgresql.conf` - Конфигурация мастера
- `postgres/master/pg_hba.conf` - Настройки аутентификации
- `postgres/master/init-master.sh` - Инициализация репликации

### PostgreSQL Standby  
- `postgres/standby/postgresql.conf` - Конфигурация standby
- `postgres/standby/start-standby.sh` - Скрипт запуска standby

### HAProxy
- `haproxy/haproxy.cfg` - Обновленная конфигурация с поддержкой master-standby

### Failover Manager
- `failover/failover_manager.py` - Основной скрипт мониторинга
- `failover/monitor.py` - Утилита для ручной проверки

## Порядок фейловера

### Автоматический фейловер
1. **Обнаружение отказа**: Failover manager обнаруживает недоступность мастера
2. **Проверка standby**: Проверяется доступность standby сервера
3. **Промоушен**: Standby промоутится в мастер (`pg_ctl promote`)
4. **Обновление HAProxy**: Перезапуск HAProxy для обновления конфигурации
5. **Логирование**: Запись события фейловера в логи

### Ручной фейловер
```bash
# Промоушен standby в мастер
docker exec postgres-standby su - postgres -c \
  "pg_ctl promote -D /var/lib/postgresql/data"

# Перезапуск HAProxy
docker restart haproxy
```

## Результаты тестирования

После запуска `demo_replication_failover.sh` вы увидите:

1. **Статус репликации**: Подтверждение работы master-standby
2. **Тест репликации данных**: Синхронизация данных между серверами  
3. **Балансировка нагрузки**: Распределение запросов через HAProxy
4. **Автоматический фейловер**: Переключение на standby при отказе мастера
5. **Восстановление**: Возврат к нормальной работе

## Метрики и мониторинг

### Основные характеристики
- Время фейловера: около 30 секунд
- RPO: примерно 1 секунда благодаря потоковой репликации
- RTO: около 30 секунд при автоматическом переключении

### Мониторинг
- Все события фейловера записываются в логи
- Метрики в JSON формате для анализа
- Статистика HAProxy доступна через веб-интерфейс

## Итоги

Эта доработка добавляет отказоустойчивость на уровне данных:

- Master-Standby репликация защищает от потери данных
- Автоматический фейловер сокращает время простоя
- Логирование позволяет анализировать работу системы
- Управление через Docker Compose остается простым

Система может использоваться в production после настройки дополнительных параметров мониторинга.
