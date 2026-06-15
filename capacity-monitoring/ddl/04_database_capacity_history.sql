/*
================================================================================
  CAPACITY MONITORING — DDL
  Tabela: dbo.database_capacity_history
  Histórico de uso por database: espaço alocado vs. consumido.
    allocated_mb = soma de todos os arquivos (data + log)
    consumed_mb  = dados realmente usados + log alocado
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE TABLE dbo.database_capacity_history
(
    history_id   BIGINT        IDENTITY(1,1) NOT NULL,
    database_id  INT                         NOT NULL,
    allocated_mb DECIMAL(18,2)               NOT NULL,
    consumed_mb  DECIMAL(18,2)               NOT NULL,
    collected_at DATETIME2(0)                NOT NULL
        CONSTRAINT DF_database_capacity_history_collected_at DEFAULT SYSDATETIME(),

    CONSTRAINT PK_database_capacity_history PRIMARY KEY CLUSTERED (history_id),
    CONSTRAINT UQ_database_capacity_history UNIQUE (database_id, collected_at),
    CONSTRAINT FK_database_capacity_history_database
        FOREIGN KEY (database_id) REFERENCES dbo.database_info(database_id)
);
GO
