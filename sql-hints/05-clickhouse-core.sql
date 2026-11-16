-- ClickHouse — SELECT, distinct, aggregates, latest state
-- Используется lab03.trade_versions. ./lab.sh core up.
-- Все запросы отключены. Выдели ОДИН блок и убери начальные "-- " у строк SQL.
-- SELECT / EXPLAIN only; no changes to data. Examples are independent.

-- [01] Read raw physical rows
-- SELECT * FROM lab03.trade_versions ORDER BY ingest_id LIMIT 10;

-- [02] count / uniqExact / composite grain
-- SELECT count() AS raw,uniqExact(ingest_id) AS deliveries,
--        uniqExact(tuple(account_id,trade_id)) AS trades
-- FROM lab03.trade_versions;

-- [03] uniq vs uniqExact — approximate vs exact
-- SELECT uniq(trade_id) AS approx,uniqExact(trade_id) AS exact_n FROM lab03.trade_versions;

-- [04] countIf / sumIf
-- Raw sum содержит историю, не latest-state PnL.
-- SELECT countIf(status='FILLED') AS filled, sumIf(pnl,status='FILLED') AS raw_pnl
-- FROM lab03.trade_versions;

-- [05] GROUP BY / HAVING — duplicates
-- SELECT account_id,trade_id,version,count() AS n FROM lab03.trade_versions
-- GROUP BY account_id,trade_id,version HAVING n>1;

-- [06] ifNull / coalesce — default только по контракту
-- SELECT ifNull(CAST(NULL AS Nullable(Int32)),0),coalesce(CAST(NULL AS Nullable(Int32)),7);

-- [07] NULL-preserving tuple — distinct payload
-- SELECT account_id,trade_id,version,uniqExact(tuple(pnl,status)) AS variants
-- FROM lab03.trade_versions GROUP BY account_id,trade_id,version HAVING variants>1;

-- [08] argMax — simple latest candidate, not conflict resolution
-- argMax может пропустить NULL payload; ties по version не определяют бизнес-победителя.
-- SELECT account_id,trade_id,argMax(pnl,version) AS candidate_pnl
-- FROM lab03.trade_versions GROUP BY account_id,trade_id;

-- [09] argMax(tuple(payload), tuple(order)) — одна строка + stable tie-break
-- Tuple сохраняет nullable элементы; ingest_id — технический tie-break, не политика конфликтов.
-- SELECT account_id,trade_id,
--        argMax(tuple(pnl,status),tuple(version,ingest_id)) AS candidate_state
-- FROM lab03.trade_versions GROUP BY account_id,trade_id;

-- [10] Tuple fields — извлечь PnL/status из одного выбранного payload
-- WITH picked AS (
--  SELECT account_id,trade_id,argMax(tuple(pnl,status),tuple(version,ingest_id)) AS st
--  FROM lab03.trade_versions GROUP BY account_id,trade_id
-- )
-- SELECT account_id,trade_id,tupleElement(st,1) AS pnl,tupleElement(st,2) AS status FROM picked;

-- [11] Window row_number — latest candidate
-- WITH r AS (
--  SELECT *,row_number() OVER(PARTITION BY account_id,trade_id ORDER BY version DESC,ingest_id DESC) AS rn
--  FROM lab03.trade_versions
-- )
-- SELECT * FROM r WHERE rn=1;

-- [12] LIMIT 1 BY — ClickHouse latest candidate
-- SELECT * FROM lab03.trade_versions ORDER BY version DESC,ingest_id DESC
-- LIMIT 1 BY account_id,trade_id;

-- [13] Latest ties: dense_rank + group
-- WITH r AS (
--  SELECT *,dense_rank() OVER(PARTITION BY account_id,trade_id ORDER BY version DESC) AS pos
--  FROM lab03.trade_versions
-- )
-- SELECT account_id,trade_id,version,uniqExact(tuple(pnl,status)) AS variants
-- FROM r WHERE pos=1 GROUP BY account_id,trade_id,version HAVING variants>1;

-- [14] groupArray / groupUniqArray — inspect versions
-- SELECT account_id,trade_id,arraySort(groupUniqArray(version)) AS versions,
--        groupArray(ingest_id) AS physical_ids
-- FROM lab03.trade_versions GROUP BY account_id,trade_id;

-- [15] toDecimal64OrNull — parse text PnL (streaming uses String)
-- SELECT toDecimal64OrNull('12.3400',4) AS valid,toDecimal64OrNull('invalid',4) AS invalid;

-- [16] dateDiff / quantileExact
-- SELECT quantileExact(0.95)(dateDiff('millisecond',event_time,ingested_at)) AS p95_ms
-- FROM lab03.trade_versions;

-- [17] Time bucket
-- SELECT toStartOfMinute(ingested_at) AS bucket,count() FROM lab03.trade_versions GROUP BY bucket ORDER BY bucket;

-- [18] EXPLAIN / SHOW CREATE — inspect storage and query plan
-- EXPLAIN SELECT * FROM lab03.trade_versions WHERE account_id='A1';

-- [19] SHOW CREATE TABLE — посмотреть ORDER BY / PARTITION BY / ENGINE
-- MergeTree ORDER BY не UNIQUE. Для ReplacingMergeTree FINAL — query-time replacement по sorting key, не бизнес-валидация.
-- SHOW CREATE TABLE lab03.trade_versions;
