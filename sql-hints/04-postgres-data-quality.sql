-- PostgreSQL — DQ, reconciliation, SLA, временные окна
-- Используется lab10. Каждая проверка независима; примеры не заменяют контракт.
-- Все запросы отключены. Выдели ОДИН блок и убери начальные "-- " у строк SQL.
-- SELECT / EXPLAIN only; no changes to data. Examples are independent.

-- [01] Duplicate immutable event ID
-- SELECT event_id,count(*) AS n FROM lab10.target_events GROUP BY event_id HAVING count(*)>1;

-- [02] Duplicate business key + version
-- Отличать повтор доставки от одинаковой версии с разным payload.
-- SELECT account_id,trade_id,version,count(*) AS n FROM lab10.source_events
-- GROUP BY account_id,trade_id,version HAVING count(*)>1;

-- [03] Same-version payload conflict (включая NULL)
-- SELECT account_id,trade_id,version,count(DISTINCT (pnl,status)) AS payloads
-- FROM lab10.source_events GROUP BY account_id,trade_id,version
-- HAVING count(DISTINCT (pnl,status))>1;

-- [04] Проверка same-ID payload mismatch без скрытия NULL
-- Физические пары; для отчёта одна строка на ID нужен pre-aggregation.
-- SELECT s.event_id,s.pnl AS source_pnl,t.pnl AS target_pnl
-- FROM lab10.source_events s JOIN lab10.target_events t ON s.event_id=t.event_id
-- WHERE s.pnl IS DISTINCT FROM t.pnl OR s.status IS DISTINCT FROM t.status;

-- [05] Невалидные business keys отдельно
-- SELECT * FROM lab10.source_events WHERE trade_id IS NULL OR account_id IS NULL;

-- [06] Проверка latest-version conflicts до дедупликации
-- WITH r AS (
--  SELECT *,dense_rank() OVER(PARTITION BY account_id,trade_id ORDER BY version DESC) AS pos
--  FROM lab10.source_events WHERE trade_id IS NOT NULL AND account_id IS NOT NULL
-- )
-- SELECT account_id,trade_id,version FROM r WHERE pos=1
-- GROUP BY account_id,trade_id,version HAVING count(DISTINCT (pnl,status))>1;

-- [07] Логический version mismatch — агрегировать обе стороны
-- WITH s AS (SELECT account_id,trade_id,max(version) AS v
--  FROM lab10.source_events WHERE trade_id IS NOT NULL AND account_id IS NOT NULL GROUP BY account_id,trade_id),
-- t AS (SELECT account_id,trade_id,max(version) AS v
--  FROM lab10.target_events WHERE trade_id IS NOT NULL AND account_id IS NOT NULL GROUP BY account_id,trade_id)
-- SELECT account_id,trade_id,s.v AS source_v,t.v AS target_v
-- FROM s JOIN t USING (account_id,trade_id) WHERE s.v IS DISTINCT FROM t.v;

-- [08] Count reconciliation не доказывает membership
-- WITH s(id) AS (VALUES(1),(2)),t(id) AS (VALUES(1),(1))
-- SELECT (SELECT count(*) FROM s) AS source_n,(SELECT count(*) FROM t) AS target_n,
--        (SELECT count(DISTINCT id) FROM t) AS target_distinct;

-- [09] Полуоткрытый интервал [from,to) — без двойного учёта
-- SELECT * FROM lab10.source_events
-- WHERE created_at>=TIMESTAMPTZ '2026-11-08 12:00:00+00'
--   AND created_at< TIMESTAMPTZ '2026-11-08 12:10:00+00';

-- [10] date_trunc — временные группы
-- SELECT date_trunc('minute',created_at) AS bucket,count(*) FROM lab10.source_events
-- GROUP BY bucket ORDER BY bucket;

-- [11] Latency interval, seconds
-- Для SLA одна строка на ожидаемый ID, отдельно earliest target.
-- SELECT s.event_id,t.available_at-s.created_at AS latency,
--        extract(epoch FROM t.available_at-s.created_at) AS seconds
-- FROM lab10.source_events s JOIN lab10.target_events t USING(event_id);

-- [12] SLA eligibility — mature expected cohort
-- WITH p AS (SELECT TIMESTAMPTZ '2026-11-08 12:20:00+00' AS as_of)
-- SELECT s.event_id,s.created_at FROM lab10.source_events s CROSS JOIN p
-- WHERE s.created_at+interval '10 minutes'<=p.as_of;

-- [13] SLA per-ID — earliest delivery + eligible source + as-of
-- Минимальный пример timing; требует доверенного event_id, payload check и независимого manifest. Отрицательная latency требует отдельной проверки.
-- WITH p AS (SELECT TIMESTAMPTZ '2026-11-08 12:20:00+00' AS cutoff),
-- s AS (SELECT event_id,min(created_at) AS created_at FROM lab10.source_events GROUP BY event_id),
-- t AS (SELECT event_id,min(available_at) AS first_seen FROM lab10.target_events,p
--       WHERE available_at<=p.cutoff GROUP BY event_id),
-- eligible AS (
--  SELECT s.event_id,s.created_at,t.first_seen FROM s CROSS JOIN p
--  LEFT JOIN t USING(event_id) WHERE s.created_at+interval '10 minutes'<=p.cutoff
-- )
-- SELECT count(*) AS eligible_n,
--        count(*) FILTER(WHERE first_seen IS NULL) AS missing,
--        count(*) FILTER(WHERE first_seen>=created_at AND first_seen<=created_at+interval '10 minutes') AS on_time,
--        round(100.0*count(*) FILTER(WHERE first_seen>=created_at AND first_seen<=created_at+interval '10 minutes')
--             /NULLIF(count(*),0),2) AS pct
-- FROM eligible;

-- [14] Empty cohort != PASS
-- WITH counts AS (SELECT 0 AS expected,0 AS verified)
-- SELECT CASE WHEN expected=0 THEN 'INDETERMINATE'
--             WHEN expected=verified THEN 'PASS' ELSE 'FAIL' END AS quality FROM counts;

-- [15] Percentile latency — PostgreSQL ordered-set aggregate
-- SELECT percentile_cont(0.95) WITHIN GROUP (ORDER BY latency_ms) AS p95
-- FROM (VALUES (50),(100),(200),(2000)) AS t(latency_ms);

-- [16] Generate series — обнаружить gaps в непрерывных sequence IDs
-- Только если контракт гарантирует непрерывную последовательность.
-- WITH actual(id) AS (VALUES (1),(2),(4)),
-- expected AS (SELECT generate_series(1,4) AS id)
-- SELECT id FROM expected EXCEPT SELECT id FROM actual;

-- [17] Duplicate delivery vs distinct event effect
-- Не доказательство идентичности payload или корректности PnL.
-- SELECT count(*) AS raw_rows,count(DISTINCT event_id) AS unique_ids,
--        count(*)-count(DISTINCT event_id) AS repeated_rows FROM lab10.target_events;
