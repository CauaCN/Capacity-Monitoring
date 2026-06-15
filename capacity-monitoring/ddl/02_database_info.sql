/*
================================================================================
  CAPACITY MONITORING — DDL
  Tabela: dbo.database_info
  Databases monitoradas, vinculadas ao servidor.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE TABLE dbo.database_info
(
    database_id   INT          IDENTITY(1,1) NOT NULL,
    server_id     INT                        NOT NULL,
    database_name NVARCHAR(128)              NOT NULL,

    CONSTRAINT PK_database_info    PRIMARY KEY CLUSTERED (database_id),
    CONSTRAINT FK_database_info_server
        FOREIGN KEY (server_id) REFERENCES dbo.server_instance(server_id),
    CONSTRAINT UQ_database_info    UNIQUE (server_id, database_name)
);
GO
