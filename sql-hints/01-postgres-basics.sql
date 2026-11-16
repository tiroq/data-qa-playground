-- PostgreSQL — SELECT, NULL, агрегация, преобразования
-- Самостоятельные VALUES-примеры либо lab10 (./lab.sh core load 10 --reset).
-- Все запросы отключены. Выдели ОДИН блок и убери начальные "-- " у строк SQL.
-- SELECT / EXPLAIN only; no changes to data. Examples are independent.

-- [01] SELECT / WHERE / AND / OR / IN / ORDER BY / LIMIT
-- SELECT trade_id, account_id, pnl, status
-- FROM lab10.source_events
-- WHERE version >= 1 AND (status IN ('FILLED','NEW') OR status IS NULL)
-- ORDER BY pnl DESC NULLS LAST, src_id LIMIT 5;

-- [02] DISTINCT — уникальные бизнес-ключи
-- SELECT DISTINCT trade_id, account_id FROM lab10.source_events;

-- [03] NULL: IS NULL, IS NOT NULL
-- SELECT * FROM lab10.source_events WHERE trade_id IS NULL OR pnl IS NULL;

-- [04] COALESCE — первое не-NULL значение
-- NULL не равно нулю; подставляй default лишь по контракту.
-- SELECT COALESCE(NULL::numeric, 7::numeric, 0) AS value;

-- [05] NULLIF — защита от деления на ноль
-- SELECT 7::numeric / NULLIF(0,0) AS ratio;

-- [06] CASE WHEN — независимая классификация
-- SELECT src_id, CASE WHEN pnl IS NULL THEN 'UNKNOWN'
--                     WHEN pnl < 0 THEN 'LOSS' ELSE 'NON_NEGATIVE' END AS outcome
-- FROM lab10.source_events;

-- [07] COUNT(*) vs COUNT(column) vs COUNT(DISTINCT)
-- SELECT count(*) AS physical, count(pnl) AS non_null_pnl,
--        count(DISTINCT event_id) AS unique_events
-- FROM lab10.source_events;

-- [08] COUNT DISTINCT composite key
-- SELECT count(DISTINCT (account_id,trade_id)) AS keys
-- FROM lab10.source_events WHERE account_id IS NOT NULL AND trade_id IS NOT NULL;

-- [09] GROUP BY / HAVING — фильтр после агрегации
-- SELECT account_id, count(*) AS n FROM lab10.source_events
-- GROUP BY account_id HAVING count(*) > 1 ORDER BY n DESC;

-- [10] FILTER — условные агрегаты
-- SELECT count(*) FILTER (WHERE status='FILLED') AS filled,
--        count(*) FILTER (WHERE status IS NULL) AS unknown,
--        sum(pnl) FILTER (WHERE status='FILLED') AS pnl
-- FROM lab10.source_events;

-- [11] SUM / AVG / MIN / MAX / ROUND / numeric
-- SUM пустого набора возвращает NULL; не считать историю версий итоговым PnL.
-- SELECT sum(pnl), round(avg(pnl),2), min(pnl), max(pnl)
-- FROM lab10.source_events;

-- [12] UNION ALL vs UNION — сохранять или схлопывать повторы
-- SELECT 1 AS id UNION ALL SELECT 1;

-- [13] INTERSECT — общие значения
-- SELECT event_id FROM lab10.source_events INTERSECT
-- SELECT event_id FROM lab10.target_events;

-- [14] EXCEPT — отсутствующие event_id
-- EXCEPT устраняет дубли; для multiplicity есть EXCEPT ALL.
-- SELECT event_id FROM lab10.source_events EXCEPT
-- SELECT event_id FROM lab10.target_events;

-- [15] EXCEPT ALL — разность с учётом кратности
-- SELECT event_id FROM lab10.source_events EXCEPT ALL
-- SELECT event_id FROM lab10.target_events;

-- [16] IS DISTINCT FROM — NULL-safe сравнение
-- SELECT NULL::numeric IS DISTINCT FROM 0 AS differs,
--        NULL::numeric IS NOT DISTINCT FROM NULL::numeric AS equal;

-- [17] CAST / :: / decimal — без float для финансов
-- SELECT CAST('12.3400' AS numeric(18,4)) AS pnl, '2'::integer AS version;

-- [18] String aggregation / ARRAY_AGG
-- SELECT account_id, string_agg(DISTINCT event_id, ', ' ORDER BY event_id) AS ids,
--        array_agg(DISTINCT version ORDER BY version) AS versions
-- FROM lab10.source_events GROUP BY account_id;

-- [19] EXPLAIN — план, без выполнения
-- EXPLAIN ANALYZE выполняет запрос; для SELECT безопасно для данных, но может быть тяжело.
-- EXPLAIN SELECT * FROM lab10.source_events WHERE trade_id=301 AND account_id='A1';
