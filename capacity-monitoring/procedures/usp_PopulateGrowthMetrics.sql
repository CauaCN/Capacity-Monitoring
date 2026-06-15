/*
================================================================================
  CAPACITY MONITORING — PROCEDURE
  dbo.usp_PopulateGrowthMetrics

  Executa um snapshot completo do servidor: registra o estado atual de cada
  database e volume, sempre — sem comparar com o snapshot anterior.

  Fluxo:
    1. Garante que o servidor existe na tabela de referência
    2. Registra databases novas (user databases online, excluindo as de sistema)
    3. Registra volumes novos detectados nos arquivos do SQL Server
    4. Coleta allocated_mb e consumed_mb de cada database (via cursor + sp_executesql,
       pois FILEPROPERTY precisa rodar no contexto do database alvo)
    5. Coleta total_mb e free_mb de cada volume via sys.dm_os_volume_stats
    6. Persiste tudo nas tabelas de histórico

  Erros por database são tratados individualmente (RAISERROR severity 10,
  apenas informativos) para não interromper a coleta dos demais.
  Erros gerais sobem com severity 16 e fazem rollback do cursor se necessário.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE OR ALTER PROCEDURE dbo.usp_PopulateGrowthMetrics AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @collected_at  DATETIME2(0)   = SYSDATETIME();
    DECLARE @server_id     INT;
    DECLARE @database_id   INT;
    DECLARE @database_name NVARCHAR(128);
    DECLARE @allocated_mb  DECIMAL(18,2);
    DECLARE @consumed_mb   DECIMAL(18,2);
    DECLARE @sql           NVARCHAR(MAX);
    DECLARE @err_msg       NVARCHAR(4000);

    DROP TABLE IF EXISTS #database_result;
    DROP TABLE IF EXISTS #volume_result;

    CREATE TABLE #database_result
    (
        database_id  INT           NOT NULL,
        allocated_mb DECIMAL(18,2) NOT NULL,
        consumed_mb  DECIMAL(18,2) NOT NULL
    );

    CREATE TABLE #volume_result
    (
        volume_name NVARCHAR(256) NOT NULL,
        total_mb    DECIMAL(18,2) NOT NULL,
        free_mb     DECIMAL(18,2) NOT NULL
    );

    BEGIN TRY

        -- 1. Registra o servidor se ainda não existir
        INSERT INTO dbo.server_instance (server_name)
        SELECT CAST(@@SERVERNAME AS NVARCHAR(128))
        WHERE NOT EXISTS
        (
            SELECT 1 FROM dbo.server_instance
            WHERE server_name = CAST(@@SERVERNAME AS NVARCHAR(128))
        );

        SELECT @server_id = server_id
        FROM dbo.server_instance
        WHERE server_name = CAST(@@SERVERNAME AS NVARCHAR(128));

        -- 2. Registra databases novas (ignora system databases e offline)
        INSERT INTO dbo.database_info (server_id, database_name)
        SELECT @server_id, d.name
        FROM sys.databases d
        WHERE d.database_id > 4
          AND d.state_desc  = 'ONLINE'
          AND NOT EXISTS
          (
              SELECT 1 FROM dbo.database_info di
              WHERE di.server_id     = @server_id
                AND di.database_name = d.name
          );

        -- 3. Registra volumes novos detectados nos arquivos do servidor
        INSERT INTO dbo.volume_info (server_id, volume_name)
        SELECT DISTINCT @server_id, vs.volume_mount_point
        FROM sys.master_files mf
        CROSS APPLY sys.dm_os_volume_stats(mf.database_id, mf.file_id) vs
        WHERE NOT EXISTS
        (
            SELECT 1 FROM dbo.volume_info vi
            WHERE vi.server_id   = @server_id
              AND vi.volume_name = vs.volume_mount_point
        );

        -- 4. Coleta uso de cada database via cursor
        --    É necessário cursor + sp_executesql porque FILEPROPERTY('SpaceUsed')
        --    só funciona dentro do contexto do database que está sendo consultado.
        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT di.database_id, di.database_name
            FROM dbo.database_info di
            WHERE di.server_id = @server_id;

        OPEN cur;
        FETCH NEXT FROM cur INTO @database_id, @database_name;

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @allocated_mb = NULL, @consumed_mb = NULL;

            BEGIN TRY

                -- allocated: soma de todos os arquivos (data + log) em MB
                SELECT @allocated_mb =
                    SUM(CAST(size AS DECIMAL(18,2))) * 8.0 / 1024
                FROM sys.master_files
                WHERE database_id = DB_ID(@database_name);

                -- consumed: espaço realmente usado nos arquivos de dados
                --           + tamanho total dos arquivos de log
                SET @sql = N'
                    USE ' + QUOTENAME(@database_name) + N';
                    SELECT @consumed_mb =
                    (
                        SUM(CASE WHEN type_desc = ''ROWS''
                                 THEN CAST(FILEPROPERTY(name, ''SpaceUsed'') AS DECIMAL(18,2))
                                 ELSE 0 END)
                        +
                        SUM(CASE WHEN type_desc = ''LOG''
                                 THEN CAST(size AS DECIMAL(18,2))
                                 ELSE 0 END)
                    ) * 8.0 / 1024
                    FROM sys.database_files;
                ';

                EXEC sp_executesql
                    @sql,
                    N'@consumed_mb DECIMAL(18,2) OUTPUT',
                    @consumed_mb OUTPUT;

                INSERT INTO #database_result (database_id, allocated_mb, consumed_mb)
                VALUES (@database_id, ISNULL(@allocated_mb, 0), ISNULL(@consumed_mb, 0));

            END TRY
            BEGIN CATCH
                SET @err_msg = CONCAT(
                    'database_capacity_collection | Database [', @database_name, '] | ',
                    ERROR_MESSAGE(), ' | Line: ', ERROR_LINE()
                );
                RAISERROR(@err_msg, 10, 1) WITH NOWAIT;
            END CATCH;

            FETCH NEXT FROM cur INTO @database_id, @database_name;
        END;

        CLOSE cur;
        DEALLOCATE cur;

        -- 5. Coleta uso atual de cada volume
        INSERT INTO #volume_result (volume_name, total_mb, free_mb)
        SELECT DISTINCT
            vs.volume_mount_point,
            CAST(vs.total_bytes     AS DECIMAL(18,2)) / 1024 / 1024,
            CAST(vs.available_bytes AS DECIMAL(18,2)) / 1024 / 1024
        FROM sys.master_files mf
        CROSS APPLY sys.dm_os_volume_stats(mf.database_id, mf.file_id) vs;

        -- 6. Persiste snapshot de databases
        INSERT INTO dbo.database_capacity_history
            (database_id, allocated_mb, consumed_mb, collected_at)
        SELECT r.database_id, r.allocated_mb, r.consumed_mb, @collected_at
        FROM #database_result r;

        -- 7. Persiste snapshot de volumes
        INSERT INTO dbo.volume_capacity_history
            (volume_id, total_mb, free_mb, collected_at)
        SELECT vi.volume_id, vr.total_mb, vr.free_mb, @collected_at
        FROM #volume_result vr
        INNER JOIN dbo.volume_info vi
            ON vi.server_id   = @server_id
           AND vi.volume_name = vr.volume_name;

    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local', 'cur') >= 0
        BEGIN
            CLOSE cur;
            DEALLOCATE cur;
        END;

        SET @err_msg = CONCAT(
            'capacity_collection | ',
            ERROR_MESSAGE(), ' | Line: ', ERROR_LINE()
        );
        RAISERROR(@err_msg, 16, 1);
    END CATCH;

    DROP TABLE IF EXISTS #database_result;
    DROP TABLE IF EXISTS #volume_result;
END;
GO
