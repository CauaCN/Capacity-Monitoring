/*
================================================================================
  CAPACITY MONITORING — DDL
  Tabela: dbo.server_instance
  Servidores conhecidos. Populado automaticamente pela procedure.
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
*/

CREATE TABLE dbo.server_instance
(
    server_id   INT          IDENTITY(1,1) NOT NULL,
    server_name NVARCHAR(128)              NOT NULL,

    CONSTRAINT PK_server_instance      PRIMARY KEY CLUSTERED (server_id),
    CONSTRAINT UQ_server_instance_name UNIQUE (server_name)
);
GO
