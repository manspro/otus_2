# Домашнее задание: Отказоустойчивость приложений (PostgreSQL)

## Обновление: Добавлена репликация PostgreSQL

После получения фидбека от преподавателя добавил отказоустойчивость на уровне данных:
- PostgreSQL Master-Standby репликация с потоковой синхронизацией
- Автоматический failover manager для мониторинга состояния
- Сбор логов и метрик производительности 
- Улучшенные скрипты для тестирования

Подробности в [README_REPLICATION.md](./README_REPLICATION.md)

---

## Описание

Демонстрация отказоустойчивости на трех уровнях:
- **База данных**: PostgreSQL Master-Standby репликация + 2 дополнительные реплики за HAProxy
- **Приложения**: 2 backend-инстанса за Nginx
- **Автоматический фейловер**: Мониторинг и автоматическое переключение

## Архитектура

```
[Клиент] → [Nginx:8080] → [Backend1/Backend2:5000] → [HAProxy:5432] → [PostgreSQL Slave1/Slave2]
```

### Компоненты:
- **postgres-slave1, postgres-slave2** - реплики PostgreSQL
- **haproxy** - балансировщик для PostgreSQL (порт 5432)
- **backend1, backend2** - Flask приложения (порт 5000)
- **nginx** - HTTP балансировщик (порт 8080)

## Быстрый старт

### 1. Запуск окружения
```bash
docker compose up -d --build
```

### 2. Проверка статуса
```bash
docker compose ps
```

### 3. Тестирование балансировки
```bash
./load-test/run.sh
```

### 4. Демонстрация отказоустойчивости
```bash
./load-test/demo_failover.sh
```

## Подробные инструкции

### Тестирование отказоустойчивости PostgreSQL

#### 1. Нормальная работа
```bash
# Отправляем запросы и видим балансировку
./load-test/run.sh
```
**Ожидаемый результат**: Чередование между backend1→slave1 и backend2→slave2

#### 2. Имитация отказа PostgreSQL
```bash
# Останавливаем одну реплику
docker kill postgres-slave1

# Проверяем работу
./load-test/run.sh
```
**Ожидаемый результат**: Все запросы идут через postgres-slave2

#### 3. Восстановление PostgreSQL
```bash
# Восстанавливаем реплику
docker compose restart postgres-slave1

# Ждем восстановления (5-10 сек)
sleep 10

# Проверяем балансировку
./load-test/run.sh
```
**Ожидаемый результат**: Балансировка восстановлена

### Тестирование отказоустойчивости Backend

#### 1. Имитация отказа Backend
```bash
# Останавливаем один backend
docker kill backend1

# Проверяем работу
curl http://localhost:8080/data
```
**Ожидаемый результат**: Все запросы обрабатывает backend2

#### 2. Восстановление Backend
```bash
# Восстанавливаем backend
docker compose restart backend1

# Проверяем балансировку
for i in {1..4}; do curl -s http://localhost:8080/data | grep backend_id; done
```
**Ожидаемый результат**: Чередование между backend1 и backend2

## Мониторинг

### Просмотр логов
```bash
# HAProxy
docker compose logs haproxy

# Nginx
docker compose logs nginx

# Backend
docker logs backend1
docker logs backend2

# PostgreSQL
docker logs postgres-slave1
docker logs postgres-slave2
```

### Проверка подключений к БД
```bash
# Прямое подключение к репликам
psql -h localhost -p 5433 -U postgres  # slave1
psql -h localhost -p 5434 -U postgres  # slave2

# Через HAProxy
psql -h localhost -p 5432 -U postgres
```

## Конфигурация

### HAProxy (`haproxy/haproxy.cfg`)
- **Health check**: `option pgsql-check user postgres`
- **Балансировка**: Round-robin между slave1 и slave2
- **Порт**: 5432

### Nginx (`nginx/nginx.conf`)
- **Upstream**: backend1:5000, backend2:5000
- **Failover**: `max_fails=2 fail_timeout=2s`
- **Порт**: 8080

### Backend (`backend/app.py`)
- **Эндпоинт**: `/data` - возвращает информацию о подключении к БД
- **Health check**: `/health`
- **Переменные окружения**: DB_HOST, BACKEND_ID

## Автоматизированные скрипты

### `load-test/run.sh`
Отправляет 20 запросов с интервалом 0.5 сек для проверки балансировки

### `load-test/demo_failover.sh`
Полная демонстрация отказоустойчивости:
1. Проверка нормальной работы
2. Имитация отказа postgres-slave1
3. Проверка работы с одной репликой
4. Восстановление и проверка балансировки

## Ожидаемые результаты

### ✅ Критерии успеха:
1. **Балансировка работает** - запросы чередуются между репликами
2. **Отказоустойчивость PostgreSQL** - при отказе одной реплики система продолжает работать
3. **Восстановление PostgreSQL** - при возврате реплики балансировка восстанавливается
4. **Отказоустойчивость Backend** - при отказе одного backend'а запросы идут на второй
5. **Восстановление Backend** - балансировка HTTP восстанавливается

### 📊 Метрики производительности:
- **Время переключения при отказе**: < 2 секунд
- **Время восстановления балансировки**: 5-10 секунд
- **Доступность системы**: 99.9% (кратковременные переключения)

## Очистка

```bash
# Остановка и удаление контейнеров
docker compose down

# Удаление образов (опционально)
docker compose down --rmi all

# Удаление volumes (опционально)
docker compose down -v
```

## Устранение неполадок

### Проблема: Контейнеры не запускаются
```bash
# Проверить логи
docker compose logs

# Пересобрать образы
docker compose build --no-cache
docker compose up -d
```

### Проблема: Балансировка не работает
```bash
# Проверить статус HAProxy
curl -s http://localhost:8080/data | jq .

# Проверить подключения к PostgreSQL
docker exec haproxy cat /etc/haproxy/haproxy.cfg
```

### Проблема: Медленное восстановление
```bash
# Увеличить время ожидания в скриптах
# Проверить health check интервалы в конфигурации
```

---

## Результат выполнения ДЗ

✅ **ЗАДАНИЕ ВЫПОЛНЕНО УСПЕШНО**

Все требования выполнены:
- Развернута инфраструктура с HAProxy и PostgreSQL репликами
- Продемонстрирована балансировка нагрузки
- Проверена отказоустойчивость и восстановление
- Созданы автоматизированные скрипты тестирования
- Подготовлена полная документация

Подробные результаты тестирования см. в файле `FAILOVER_RESULTS.md`
