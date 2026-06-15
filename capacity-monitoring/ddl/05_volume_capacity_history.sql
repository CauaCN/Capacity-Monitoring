/*
================================================================================
  CAPACITY MONITORING — DDL
  Tabela: dbo.volume_capacity_history
  Histórico de uso por volume: espaço total vs. livre.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE TABLE dbo.volume_capacity_history
(
    history_id   BIGINT        IDENTITY(1,1) NOT NULL,
    volume_id    INT                         NOT NULL,
    total_mb     DECIMAL(18,2)               NOT NULL,
    free_mb      DECIMAL(18,2)               NOT NULL,
    collected_at DATETIME2(0)                NOT NULL
        CONSTRAINT DF_volume_capacity_history_collected_at DEFAULT SYSDATETIME(),

    CONSTRAINT PK_volume_capacity_history PRIMARY KEY CLUSTERED (history_id),
    CONSTRAINT UQ_volume_capacity_history UNIQUE (volume_id, collected_at),
    CONSTRAINT FK_volume_capacity_history_volume
        FOREIGN KEY (volume_id) REFERENCES dbo.volume_info(volume_id)
);
GO
