# SQL hints — PostgreSQL & ClickHouse

**102 атомарных примеров.** Все SQL-строки закомментированы: запуск целого файла не меняет данные и не выполняет запросы. Выбери один блок [NN], выдели только его SQL-строки и убери начальные `-- ` (например, Toggle Line Comment в IDE). Не снимай комментарии с заголовка или пояснения. Каждый пример независим. Без подстановки таблиц работают примеры на VALUES / arrayJoin / константах.

| Файл | Содержание | Примеров |
|---|---|---:|
| [01-postgres-basics.sql](01-postgres-basics.sql) | PostgreSQL — SELECT, NULL, агрегация, преобразования | 19 |
| [02-postgres-joins-cte.sql](02-postgres-joins-cte.sql) | PostgreSQL — JOIN, отсутствующая сторона, последовательность CTE | 19 |
| [03-postgres-windows.sql](03-postgres-windows.sql) | PostgreSQL — window functions, latest state, versions | 12 |
| [04-postgres-data-quality.sql](04-postgres-data-quality.sql) | PostgreSQL — DQ, reconciliation, SLA, временные окна | 17 |
| [05-clickhouse-core.sql](05-clickhouse-core.sql) | ClickHouse — SELECT, distinct, aggregates, latest state | 19 |
| [06-clickhouse-joins-streaming.sql](06-clickhouse-joins-streaming.sql) | ClickHouse — JOIN, null handling, CTE, Kafka/DQ | 16 |

## Запуск

```bash
./lab.sh core up
# Только если lab10 ещё не подготовлена или нужен сознательный сброс:
./lab.sh core load 10 --reset
./lab.sh core pg
# В отдельном терминале:
./lab.sh core ch
```

PostgreSQL: `lab10.source_events`, `lab10.target_events`.
ClickHouse: `lab03.trade_versions`. Примеры с `streaming_lab.raw_events` требуют
запущенного Unified Lab и опубликованного run. Не сбрасывай свои решения ради справочника.
Команды запуска и порты: [INTERVIEW.md](../INTERVIEW.md).

## Быстрый поиск

- Отсутствующая сторона FULL JOIN → 02: COALESCE ключа / CASE по PK; 06: join_use_nulls.
- Цепочки CTE → 02: base → filter → aggregate; aggregate BEFORE join; 06: ClickHouse CTE.
- NULL-safe comparison → 01: IS DISTINCT FROM; в ClickHouse проверяй NULL и настройки JOIN.
- Latest state → 03 и 05: ROW_NUMBER, DISTINCT ON, argMax tuple, LIMIT BY.
- DQ → 04 и 06: duplicates, missing, same-version conflicts, payload, SLA, partition affinity.

Все запросы read-only (SELECT, WITH SELECT, EXPLAIN, SHOW). Они иллюстрируют
отдельный приём, а не готовый production-quality отчёт. Например, технический
tie-breaker не решает бизнес-конфликт, а совпадающие counts не доказывают
полноту. PostgreSQL и ClickHouse являются разными SQL диалектами.
Проверяй ограничения, реальную схему и результаты при запуске.

Используй справочник для подготовки и разрешённых open-book упражнений;
если интервью предполагает независимое решение без подсказок, закрой его.
