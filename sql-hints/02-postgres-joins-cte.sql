-- PostgreSQL — JOIN, отсутствующая сторона, последовательность CTE
-- Блоки с VALUES не требуют таблиц; остальные используют lab10.
-- Все запросы отключены. Выдели ОДИН блок и убери начальные "-- " у строк SQL.
-- SELECT / EXPLAIN only; no changes to data. Examples are independent.

-- [01] INNER JOIN — только совпавшие
-- WITH s(id) AS (VALUES (1),(2)), t(id) AS (VALUES (2),(3))
-- SELECT s.id,t.id FROM s INNER JOIN t ON s.id=t.id;

-- [02] LEFT JOIN — все source, даже без target
-- WITH s(id) AS (VALUES (1),(2)), t(id) AS (VALUES (2),(3))
-- SELECT s.id,t.id AS target_id FROM s LEFT JOIN t ON s.id=t.id;

-- [03] RIGHT JOIN — все target
-- WITH s(id) AS (VALUES (1),(2)), t(id) AS (VALUES (2),(3))
-- SELECT s.id AS source_id,t.id FROM s RIGHT JOIN t ON s.id=t.id;

-- [04] FULL OUTER JOIN + COALESCE — ключ из существующей стороны
-- WITH s(id,val) AS (VALUES (1,'a'),(2,'b')),
--      t(id,val) AS (VALUES (2,'B'),(3,'C'))
-- SELECT COALESCE(s.id,t.id) AS id, s.val AS source_val, t.val AS target_val
-- FROM s FULL OUTER JOIN t ON s.id=t.id ORDER BY id;

-- [05] Выбор поля при отсутствии строки, не при NULL payload
-- Для id=1 сохраняется NULL из source; COALESCE(s.pnl,t.pnl) ошибочно дал бы 50.
-- WITH s(id,pnl) AS (VALUES (1,NULL::numeric),(2,15)),
--      t(id,pnl) AS (VALUES (1,50::numeric),(3,7))
-- SELECT COALESCE(s.id,t.id) AS id,
--        CASE WHEN s.id IS NOT NULL THEN s.pnl ELSE t.pnl END AS chosen_pnl
-- FROM s FULL JOIN t ON s.id=t.id ORDER BY id;

-- [06] FULL JOIN + CASE — статусы наличия сторон
-- WITH s(id) AS (VALUES (1),(2)), t(id) AS (VALUES (2),(3))
-- SELECT COALESCE(s.id,t.id) AS id,
--        CASE WHEN s.id IS NULL THEN 'ORPHAN'
--             WHEN t.id IS NULL THEN 'MISSING' ELSE 'MATCHED' END AS state
-- FROM s FULL JOIN t ON s.id=t.id ORDER BY id;

-- [07] Составной business key в JOIN
-- Это физические пары; дубли могут размножить строки.
-- SELECT s.src_id,t.target_id FROM lab10.source_events s
-- JOIN lab10.target_events t ON s.trade_id=t.trade_id AND s.account_id=t.account_id;

-- [08] LEFT ANTI JOIN через NOT EXISTS
-- SELECT s.event_id FROM lab10.source_events s
-- WHERE NOT EXISTS (SELECT 1 FROM lab10.target_events t WHERE t.event_id=s.event_id);

-- [09] LEFT ANTI JOIN через non-NULL target PK
-- Проверять PK, а не nullable payload.
-- SELECT s.event_id FROM lab10.source_events s
-- LEFT JOIN lab10.target_events t ON t.event_id=s.event_id
-- WHERE t.target_id IS NULL;

-- [10] SEMI JOIN через EXISTS — без размножения source
-- SELECT s.src_id FROM lab10.source_events s
-- WHERE EXISTS (SELECT 1 FROM lab10.target_events t WHERE t.event_id=s.event_id);

-- [11] NOT IN trap — NULL в подзапросе
-- Результат пустой: UNKNOWN. Обычно используй NOT EXISTS.
-- SELECT 1 AS id WHERE 1 NOT IN (2,NULL);

-- [12] Фильтры target в ON — сохранить LEFT JOIN
-- WHERE t.status='FILLED' после LEFT JOIN удалит строки без target.
-- SELECT s.src_id,t.target_id FROM lab10.source_events s
-- LEFT JOIN lab10.target_events t ON s.event_id=t.event_id AND t.status='FILLED';

-- [13] JOIN ... USING — объединённые колонки ключа
-- WITH s(id) AS (VALUES (1)), t(id) AS (VALUES (2))
-- SELECT id FROM s FULL JOIN t USING (id) ORDER BY id;

-- [14] CROSS JOIN — декартово произведение
-- WITH s(id) AS (VALUES (1),(2)), t(id) AS (VALUES (3),(4))
-- SELECT s.id,t.id FROM s CROSS JOIN t;

-- [15] CTE chain — base → filter → aggregate → final
-- WITH base AS (SELECT * FROM lab10.source_events),
-- valid AS (SELECT * FROM base WHERE trade_id IS NOT NULL AND account_id IS NOT NULL),
-- summary AS (SELECT account_id, count(*) AS n FROM valid GROUP BY account_id)
-- SELECT * FROM summary WHERE n>1 ORDER BY n DESC;

-- [16] Несколько независимых CTE + FULL JOIN — aggregate BEFORE join
-- Одна строка на ключ. Ноль — только для count отсутствующей группы.
-- WITH s AS (
--   SELECT trade_id,account_id,count(*) AS n FROM lab10.source_events
--   WHERE trade_id IS NOT NULL AND account_id IS NOT NULL GROUP BY trade_id,account_id
-- ), t AS (
--   SELECT trade_id,account_id,count(*) AS n FROM lab10.target_events
--   WHERE trade_id IS NOT NULL AND account_id IS NOT NULL GROUP BY trade_id,account_id
-- )
-- SELECT COALESCE(s.trade_id,t.trade_id) AS trade_id,
--        COALESCE(s.account_id,t.account_id) AS account_id,
--        COALESCE(s.n,0) AS source_n, COALESCE(t.n,0) AS target_n
-- FROM s FULL JOIN t USING (trade_id,account_id);

-- [17] LEFT JOIN LATERAL — top 1 target на строку source
-- Выбор представителя не разрешает конфликт одинаковой версии.
-- SELECT s.src_id,t.target_id,t.version
-- FROM lab10.source_events s
-- LEFT JOIN LATERAL (
--   SELECT target_id,version FROM lab10.target_events t
--   WHERE t.trade_id=s.trade_id AND t.account_id=s.account_id
--   ORDER BY version DESC,available_at DESC,target_id DESC LIMIT 1
-- ) t ON true;

-- [18] Скалярный подзапрос — одно значение
-- SELECT src_id,pnl,(SELECT avg(pnl) FROM lab10.source_events) AS mean_pnl
-- FROM lab10.source_events;

-- [19] CTE параметр / as-of cutoff
-- WITH params AS (SELECT TIMESTAMPTZ '2026-11-08 12:10:00+00' AS cutoff)
-- SELECT s.* FROM lab10.source_events s CROSS JOIN params p WHERE s.created_at<=p.cutoff;
