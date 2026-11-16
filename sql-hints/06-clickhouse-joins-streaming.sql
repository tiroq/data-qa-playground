-- ClickHouse — JOIN, null handling, CTE, Kafka/DQ
-- Первые примеры без таблиц; последние требуют ./lab.sh unified up и seeded run.
-- Все запросы отключены. Выдели ОДИН блок и убери начальные "-- " у строк SQL.
-- SELECT / EXPLAIN only; no changes to data. Examples are independent.

-- [01] FULL OUTER JOIN + join_use_nulls=1 + COALESCE
-- По умолчанию отсутствующая сторона может дать default (0/''), а не NULL для non-nullable полей.
-- WITH s AS (SELECT arrayJoin([1,2]) AS id), t AS (SELECT arrayJoin([2,3]) AS id)
-- SELECT coalesce(s.id,t.id) AS key_id,s.id AS source_id,t.id AS target_id
-- FROM s FULL OUTER JOIN t ON s.id=t.id ORDER BY key_id SETTINGS join_use_nulls=1;

-- [02] LEFT JOIN + match marker — даже при default values
-- WITH s AS (SELECT arrayJoin([1,2]) AS id),
-- t AS (SELECT 2 AS id,1 AS present)
-- SELECT s.id,if(t.present=1,'MATCHED','MISSING') AS state
-- FROM s LEFT JOIN t ON s.id=t.id SETTINGS join_use_nulls=0;

-- [03] Pick payload by presence — preserve actual NULL
-- WITH s AS (SELECT 1 AS id,CAST(NULL AS Nullable(Int32)) AS pnl),
-- t AS (SELECT 1 AS id,7 AS pnl)
-- SELECT if(isNotNull(s.id),s.pnl,t.pnl) AS chosen_pnl
-- FROM s FULL JOIN t ON s.id=t.id SETTINGS join_use_nulls=1;

-- [04] LEFT ANTI JOIN — отсутствующие keys
-- WITH s AS (SELECT arrayJoin([1,2]) AS id), t AS (SELECT arrayJoin([2,3]) AS id)
-- SELECT s.id FROM s LEFT ANTI JOIN t ON s.id=t.id;

-- [05] LEFT SEMI JOIN — membership without row multiplication
-- WITH s AS (SELECT arrayJoin([1,2]) AS id), t AS (SELECT arrayJoin([2,2,3]) AS id)
-- SELECT s.id FROM s LEFT SEMI JOIN t ON s.id=t.id;

-- [06] ANY JOIN — at most one match, not deterministic latest selection
-- Не использовать ANY как решение конфликта payload.
-- WITH s AS (SELECT 1 AS id), t AS (SELECT arrayJoin([4,5]) AS payload,1 AS id)
-- SELECT s.id,t.payload FROM s LEFT ANY JOIN t ON s.id=t.id;

-- [07] CTE series — independent aggregation before FULL JOIN
-- WITH s AS (SELECT id,count() AS n FROM (SELECT arrayJoin([1,1,2]) AS id) GROUP BY id),
-- t AS (SELECT id,count() AS n FROM (SELECT arrayJoin([2,3,3]) AS id) GROUP BY id)
-- SELECT coalesce(s.id,t.id) AS key_id,ifNull(s.n,0) AS source_n,ifNull(t.n,0) AS target_n
-- FROM s FULL JOIN t ON s.id=t.id ORDER BY key_id SETTINGS join_use_nulls=1;

-- [08] CTE chain — filter → aggregate → final
-- ClickHouse CTE не является гарантированно материализованным snapshot.
-- WITH base AS (SELECT * FROM lab03.trade_versions WHERE version>=1),
-- summary AS (SELECT account_id,count() AS n FROM base GROUP BY account_id)
-- SELECT * FROM summary WHERE n>1 ORDER BY n DESC;

-- [09] Confirmed raw vs distinct events per run
-- SELECT run_id,count() AS physical,uniqExact(event_id) AS distinct_events,
--        uniqExact(tuple(account_id,trade_id)) AS trades
-- FROM streaming_lab.raw_events GROUP BY run_id;

-- [10] Payload conflict per immutable event
-- SELECT run_id,event_id,uniqExact(tuple(account_id,trade_id,version,pnl,status,event_time)) AS variants
-- FROM streaming_lab.raw_events GROUP BY run_id,event_id HAVING variants>1;

-- [11] Detect cross-partition business-key versions
-- SELECT run_id,account_id,trade_id,uniqExact(kafka_partition) AS partitions
-- FROM streaming_lab.raw_events GROUP BY run_id,account_id,trade_id HAVING partitions>1;

-- [12] Kafka coordinates vs immutable event identity
-- SELECT run_id,kafka_topic,kafka_partition,kafka_offset,count() AS deliveries
-- FROM streaming_lab.raw_events GROUP BY run_id,kafka_topic,kafka_partition,kafka_offset
-- HAVING deliveries>1;

-- [13] Offset span per partition — not proof of completeness
-- Run-specific gaps may be valid; offset progression ≠ sink durability.
-- SELECT run_id,kafka_partition,min(kafka_offset) AS first_offset,
-- max(kafka_offset) AS last_offset,uniqExact(kafka_offset) AS seen
-- FROM streaming_lab.raw_events GROUP BY run_id,kafka_partition;

-- [14] Inspect malformed decimal payload before aggregates
-- SELECT run_id,event_id,pnl FROM streaming_lab.raw_events
-- WHERE toDecimal64OrNull(pnl,4) IS NULL;

-- [15] Availability delay — parse source event_time string
-- SELECT run_id,event_id,dateDiff('millisecond',
-- parseDateTime64BestEffortOrNull(event_time,3,'UTC'),available_at) AS latency_ms
-- FROM streaming_lab.raw_events;

-- [16] Raw history versus candidate latest versions
-- Сначала проверить max-version ties и event_id payload, только потом финансовый aggregate.
-- SELECT run_id,account_id,trade_id,max(version) AS max_version,count() AS physical_rows
-- FROM streaming_lab.raw_events GROUP BY run_id,account_id,trade_id;
