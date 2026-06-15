/*
================================================================================
  CAPACITY MONITORING — QUERY
  Crescimento médio + projeção por database

  Mesma lógica da query de volume: cada snapshot = 1 dia (ROW_NUMBER).
  Calcula crescimento médio diário e projeta consumed_mb e allocated_mb
  para daqui a 90 dias com base nessa média.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

WITH db_numbered AS
(
    SELECT
        di.database_name,
        dch.consumed_mb,
        dch.allocated_mb,
        ROW_NUMBER() OVER
        (
            PARTITION BY dch.database_id
            ORDER BY dch.collected_at, dch.history_id
        ) AS day_num
    FROM dbo.database_capacity_history dch
    INNER JOIN dbo.database_info di ON di.database_id = dch.database_id
),
db_growth AS
(
    SELECT
        cur.database_name,
        cur.consumed_mb  - prev.consumed_mb  AS daily_growth_consumed_mb,
        cur.allocated_mb - prev.allocated_mb AS daily_growth_allocated_mb,
        cur.consumed_mb,
        cur.allocated_mb
    FROM db_numbered cur
    INNER JOIN db_numbered prev
        ON prev.database_name = cur.database_name
       AND prev.day_num       = cur.day_num - 1
)
SELECT
    database_name                                                        AS [Database],
    CAST(AVG(daily_growth_consumed_mb)  AS DECIMAL(18,2))               AS [Crescimento consumed MB/dia],
    CAST(AVG(daily_growth_allocated_mb) AS DECIMAL(18,2))               AS [Crescimento allocated MB/dia],
    CAST(MAX(consumed_mb)               AS DECIMAL(18,2))               AS [Consumed MB atual],
    CAST(MAX(allocated_mb)              AS DECIMAL(18,2))               AS [Allocated MB atual],
    CAST(
        MAX(consumed_mb) + AVG(daily_growth_consumed_mb)  * 90
    AS DECIMAL(18,2))                                                    AS [Consumed MB projetado (90d)],
    CAST(
        MAX(allocated_mb) + AVG(daily_growth_allocated_mb) * 90
    AS DECIMAL(18,2))                                                    AS [Allocated MB projetado (90d)]
FROM db_growth
GROUP BY database_name
ORDER BY [Crescimento consumed MB/dia] DESC;
GO
