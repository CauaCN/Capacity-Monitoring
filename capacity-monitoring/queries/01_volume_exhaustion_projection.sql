/*
================================================================================
  CAPACITY MONITORING — QUERY
  Projeção de esgotamento por volume

  Mostra quantos "dias" de espaço livre ainda restam em cada volume,
  baseado na média de crescimento diário observada no histórico.

  Nota: cada registro de histórico é tratado como um "dia", independente
  do timestamp real. Isso permite inserir snapshots manuais sem alterar datas.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

WITH volume_numbered AS
(
    -- Numera cada snapshot por volume em ordem cronológica
    SELECT
        vi.volume_name,
        vch.free_mb,
        vch.total_mb,
        ROW_NUMBER() OVER
        (
            PARTITION BY vch.volume_id
            ORDER BY vch.collected_at, vch.history_id
        ) AS day_num
    FROM dbo.volume_capacity_history vch
    INNER JOIN dbo.volume_info vi ON vi.volume_id = vch.volume_id
),
volume_growth AS
(
    -- Calcula o consumo entre cada par de snapshots consecutivos
    -- Filtra apenas períodos onde o espaço livre realmente diminuiu
    SELECT
        cur.volume_name,
        cur.free_mb,
        cur.total_mb,
        prev.free_mb AS prev_free_mb
    FROM volume_numbered cur
    INNER JOIN volume_numbered prev
        ON prev.volume_name = cur.volume_name
       AND prev.day_num     = cur.day_num - 1
    WHERE prev.free_mb > cur.free_mb
)
SELECT
    volume_name,
    CAST(AVG(prev_free_mb - free_mb)                                    AS DECIMAL(18,2)) AS avg_daily_growth_mb,
    CAST(MAX(free_mb)                                                   AS DECIMAL(18,2)) AS free_mb_atual,
    CAST(MAX(total_mb - free_mb)                                        AS DECIMAL(18,2)) AS used_mb_atual,
    CAST(MAX(free_mb) / NULLIF(AVG(prev_free_mb - free_mb), 0)         AS DECIMAL(18,2)) AS dias_restantes,
    DATEADD(DAY,
        CAST(MAX(free_mb) / NULLIF(AVG(prev_free_mb - free_mb), 0) AS INT),
        GETDATE()
    )                                                                                      AS data_estimada_esgotamento
FROM volume_growth
GROUP BY volume_name
ORDER BY dias_restantes;
GO
