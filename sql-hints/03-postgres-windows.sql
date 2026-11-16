-- PostgreSQL — window functions, latest state, versions
-- Используется lab10. Синтетические выборки — не готовый reconciliation report.
-- Все запросы отключены. Выдели ОДИН блок и убери начальные "-- " у строк SQL.
-- SELECT / EXPLAIN only; no changes to data. Examples are independent.

-- [01] ROW_NUMBER — нумерация по ключу
-- SELECT *,row_number() OVER (PARTITION BY account_id,trade_id
--                            ORDER BY version DESC,created_at DESC,src_id DESC) AS rn
-- FROM lab10.source_events;

-- [02] ROW_NUMBER in CTE — выбрать latest physical representative
-- Физический tie-breaker НЕ валидирует конфликт max version.
-- WITH ranked AS (
--   SELECT *,row_number() OVER (PARTITION BY account_id,trade_id
--                              ORDER BY version DESC,created_at DESC,src_id DESC) AS rn
--   FROM lab10.source_events WHERE trade_id IS NOT NULL AND account_id IS NOT NULL
-- )
-- SELECT * FROM ranked WHERE rn=1;

-- [03] DISTINCT ON — PostgreSQL-specific latest row
-- SELECT DISTINCT ON (account_id,trade_id) *
-- FROM lab10.source_events WHERE trade_id IS NOT NULL AND account_id IS NOT NULL
-- ORDER BY account_id,trade_id,version DESC,created_at DESC,src_id DESC;

-- [04] DENSE_RANK — все строки максимальной версии, включая ties
-- WITH r AS (SELECT *,dense_rank() OVER (
--   PARTITION BY account_id,trade_id ORDER BY version DESC) AS pos
-- FROM lab10.source_events)
-- SELECT * FROM r WHERE pos=1;

-- [05] RANK vs DENSE_RANK vs ROW_NUMBER
-- SELECT v, rank() OVER(ORDER BY v DESC), dense_rank() OVER(ORDER BY v DESC),
--        row_number() OVER(ORDER BY v DESC)
-- FROM (VALUES (8),(8),(7)) AS t(v);

-- [06] MAX(version) OVER — метка последней версии
-- SELECT *,max(version) OVER (PARTITION BY account_id,trade_id) AS max_version
-- FROM lab10.source_events;

-- [07] LAG / LEAD — соседняя запись в порядке ingestion
-- SELECT event_id,version,lag(version) OVER w AS prev_version,
--        lead(version) OVER w AS next_version
-- FROM lab10.target_events
-- WINDOW w AS (PARTITION BY account_id,trade_id ORDER BY available_at,target_id);

-- [08] Running SUM — explicit ROWS frame
-- Демонстрация окна, не финансовый итог для snapshot PnL.
-- SELECT created_at,pnl,sum(pnl) OVER (ORDER BY created_at,src_id
--   ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_total
-- FROM lab10.source_events;

-- [09] FIRST_VALUE / LAST_VALUE — явный frame
-- SELECT src_id,first_value(version) OVER w AS first_v,last_value(version) OVER w AS last_v
-- FROM lab10.source_events
-- WINDOW w AS (PARTITION BY account_id,trade_id ORDER BY version,src_id
-- ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING);

-- [10] COUNT OVER — число физических записей без GROUP BY collapse
-- SELECT src_id,event_id,count(*) OVER (PARTITION BY event_id) AS deliveries
-- FROM lab10.source_events;

-- [11] Top-N per group — фильтр после window
-- WITH r AS (SELECT *,row_number() OVER
--   (PARTITION BY account_id ORDER BY pnl DESC NULLS LAST,src_id) AS rn
--   FROM lab10.source_events)
-- SELECT * FROM r WHERE rn<=2;

-- [12] MAX version via grouped CTE + join — сохраняем все ties
-- WITH max_v AS (
--   SELECT trade_id,account_id,max(version) AS v FROM lab10.source_events
--   WHERE trade_id IS NOT NULL AND account_id IS NOT NULL GROUP BY trade_id,account_id
-- )
-- SELECT s.* FROM lab10.source_events s JOIN max_v m
-- ON s.trade_id=m.trade_id AND s.account_id=m.account_id AND s.version=m.v;
