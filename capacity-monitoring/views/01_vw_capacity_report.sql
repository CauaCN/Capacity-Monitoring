/*
================================================================================
  CAPACITY MONITORING — VIEW
  dbo.vw_capacity_report

  Une crescimento de databases e estado dos volumes em uma única consulta
  para exportação de relatório. Cada linha = um database + o volume do servidor.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE OR ALTER VIEW dbo.vw_capacity_report AS

-- ── Crescimento de databases ──────────────────────────────────────────────
WITH db_numbered AS
(
    SELECT
        si.server_name,
        di.database_name,
        dch.database_id,
        dch.consumed_mb,
        dch.allocated_mb,
        ROW_NUMBER() OVER
        (
            PARTITION BY dch.database_id
            ORDER BY dch.collected_at, dch.history_id
        ) AS day_num
    FROM dbo.database_capacity_history dch
    INNER JOIN dbo.database_info   di ON di.database_id = dch.database_id
    INNER JOIN dbo.server_instance si ON si.server_id   = di.server_id
),
db_growth AS
(
    SELECT
        cur.server_name,
        cur.database_name,
        cur.consumed_mb  - prev.consumed_mb  AS daily_growth_consumed_mb,
        cur.allocated_mb - prev.allocated_mb AS daily_growth_allocated_mb,
        cur.consumed_mb,
        cur.allocated_mb
    FROM db_numbered cur
    INNER JOIN db_numbered prev
        ON prev.database_name = cur.database_name
       AND prev.day_num       = cur.day_num - 1
),
db_summary AS
(
    SELECT
        server_name,
        database_name,
        CAST(AVG(daily_growth_consumed_mb)                            AS DECIMAL(18,2)) AS crescimento_consumed_mb_dia,
        CAST(AVG(daily_growth_allocated_mb)                           AS DECIMAL(18,2)) AS crescimento_allocated_mb_dia,
        CAST(MAX(consumed_mb)                                         AS DECIMAL(18,2)) AS consumed_mb_atual,
        CAST(MAX(allocated_mb)                                        AS DECIMAL(18,2)) AS allocated_mb_atual,
        CAST(MAX(consumed_mb)  + AVG(daily_growth_consumed_mb)  * 90  AS DECIMAL(18,2)) AS consumed_mb_proj_90d,
        CAST(MAX(allocated_mb) + AVG(daily_growth_allocated_mb) * 90  AS DECIMAL(18,2)) AS allocated_mb_proj_90d
    FROM db_growth
    GROUP BY server_name, database_name
),

-- ── Estado e projeção de volumes ──────────────────────────────────────────
vol_numbered AS
(
    SELECT
        si.server_name,
        vi.volume_name,
        vch.free_mb,
        vch.total_mb,
        ROW_NUMBER() OVER
        (
            PARTITION BY vch.volume_id
            ORDER BY vch.collected_at, vch.history_id
        ) AS day_num
    FROM dbo.volume_capacity_history vch
    INNER JOIN dbo.volume_info     vi ON vi.volume_id  = vch.volume_id
    INNER JOIN dbo.server_instance si ON si.server_id  = vi.server_id
),
vol_growth AS
(
    SELECT
        cur.server_name,
        cur.volume_name,
        cur.free_mb,
        cur.total_mb,
        prev.free_mb AS prev_free_mb
    FROM vol_numbered cur
    INNER JOIN vol_numbered prev
        ON prev.server_name  = cur.server_name
       AND prev.volume_name  = cur.volume_name
       AND prev.day_num      = cur.day_num - 1
    WHERE prev.free_mb > cur.free_mb
),
vol_summary AS
(
    SELECT
        server_name,
        volume_name,
        CAST(AVG(prev_free_mb - free_mb)                              AS DECIMAL(18,2)) AS crescimento_used_mb_dia,
        CAST(MAX(free_mb)                                             AS DECIMAL(18,2)) AS free_mb_atual,
        CAST(MAX(total_mb)                                            AS DECIMAL(18,2)) AS total_mb,
        CAST(MAX(free_mb) / NULLIF(AVG(prev_free_mb - free_mb), 0)   AS DECIMAL(18,2)) AS dias_restantes,
        DATEADD(DAY,
            CAST(MAX(free_mb) / NULLIF(AVG(prev_free_mb - free_mb), 0) AS INT),
            GETDATE()
        )                                                                                AS data_estimada_esgotamento
    FROM vol_growth
    GROUP BY server_name, volume_name
)

-- ── Resultado final ───────────────────────────────────────────────────────
SELECT
    db.server_name                                    AS [Servidor],
    db.database_name                                  AS [Database],

    -- Database
    db.consumed_mb_atual                              AS [Consumed MB],
    db.allocated_mb_atual                             AS [Allocated MB],
    db.crescimento_consumed_mb_dia                    AS [Crescimento consumed MB/dia],
    db.crescimento_allocated_mb_dia                   AS [Crescimento allocated MB/dia],
    db.consumed_mb_proj_90d                           AS [Consumed MB projetado (90d)],
    db.allocated_mb_proj_90d                          AS [Allocated MB projetado (90d)],

    -- Volume
    v.volume_name                                     AS [Volume],
    v.total_mb                                        AS [Volume Total MB],
    v.free_mb_atual                                   AS [Volume Free MB],
    v.crescimento_used_mb_dia                         AS [Volume crescimento MB/dia],
    v.dias_restantes                                  AS [Dias até esgotamento],
    v.data_estimada_esgotamento                       AS [Data estimada esgotamento],
    CASE
        WHEN v.dias_restantes IS NULL    THEN N'OK'
        WHEN v.dias_restantes <= 30      THEN N'CRÍTICO'
        WHEN v.dias_restantes <= 60      THEN N'ATENÇÃO'
        WHEN v.dias_restantes <= 90      THEN N'AVISO'
        ELSE                                  N'OK'
    END                                               AS [Risco]

FROM       db_summary db
LEFT JOIN  vol_summary v ON v.server_name = db.server_name;
GO
