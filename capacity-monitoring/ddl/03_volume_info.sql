/*
================================================================================
  CAPACITY MONITORING — DDL
  Tabela: dbo.volume_info
  Volumes de disco detectados via sys.dm_os_volume_stats.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE TABLE dbo.volume_info
(
    volume_id   INT           IDENTITY(1,1) NOT NULL,
    server_id   INT                         NOT NULL,
    volume_name NVARCHAR(256)               NOT NULL,

    CONSTRAINT PK_volume_info    PRIMARY KEY CLUSTERED (volume_id),
    CONSTRAINT FK_volume_info_server
        FOREIGN KEY (server_id) REFERENCES dbo.server_instance(server_id),
    CONSTRAINT UQ_volume_info    UNIQUE (server_id, volume_name)
);
GO
