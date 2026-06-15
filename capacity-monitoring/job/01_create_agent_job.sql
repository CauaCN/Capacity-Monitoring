/*
================================================================================
  CAPACITY MONITORING — SQL Agent Job
  Executa dbo.usp_PopulateGrowthMetrics todo dia às 09:00.
  Ajuste @target_db e @owner_login_name conforme seu ambiente.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

USE msdb;
GO

EXEC sp_add_job
    @job_name         = N'Capacity Monitoring — Daily Snapshot',
    @enabled          = 1,
    @owner_login_name = N'sa';

EXEC sp_add_jobstep
    @job_name      = N'Capacity Monitoring — Daily Snapshot',
    @step_name     = N'Executar usp_PopulateGrowthMetrics',
    @subsystem     = N'TSQL',
    @command       = N'EXEC dbo.usp_PopulateGrowthMetrics;',
    @database_name = N'master';      

EXEC sp_add_schedule
    @schedule_name     = N'Capacity Monitoring — 09:00 Daily',
    @freq_type         = 4,           -- diário
    @freq_interval     = 1,
    @active_start_time = 90000;       -- 09:00:00

EXEC sp_attach_schedule
    @job_name      = N'Capacity Monitoring — Daily Snapshot',
    @schedule_name = N'Capacity Monitoring — 09:00 Daily';

EXEC sp_add_jobserver
    @job_name    = N'Capacity Monitoring — Daily Snapshot',
    @server_name = N'(local)';
GO
