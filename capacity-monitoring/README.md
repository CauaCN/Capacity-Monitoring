# Capacity Monitoring — SQL Server

Rastreia crescimento de databases e volumes de disco ao longo do tempo,
projetando esgotamento de espaço com base no histórico de coletas.

**Autor:** Cauã Novaes Albuquerque  
**Criado em:** 15/06/2026

---

## Estrutura de pastas

```
capacity-monitoring/
├── ddl/
│   ├── 01_server_instance.sql             -- Servidores monitorados
│   ├── 02_database_info.sql               -- Databases monitoradas
│   ├── 03_volume_info.sql                 -- Volumes de disco
│   ├── 04_database_capacity_history.sql   -- Histórico de uso por database
│   └── 05_volume_capacity_history.sql     -- Histórico de uso por volume
├── procedures/
│   └── usp_PopulateGrowthMetrics.sql      -- Coleta e persiste snapshots
├── views/
│   └── 01_vw_capacity_report.sql          -- View unificada para relatório
├── job/
│   └── 01_create_agent_job.sql            -- SQL Agent Job (09:00 diário)
├── queries/
│   ├── 01_volume_exhaustion_projection.sql -- Projeção de esgotamento por volume
│   └── 02_database_avg_growth.sql          -- Crescimento médio + projeção por database
└── python/
    ├── report.py                           -- Exporta a view como .xlsx e envia por e-mail
    └── .env.example                        -- Modelo de configuração (credenciais)
```

---

## Instalação

### 1. Criar as tabelas
Execute os scripts da pasta `ddl/` em ordem (01 → 05).

### 2. Criar a procedure e a view
```sql
-- procedures/usp_PopulateGrowthMetrics.sql
-- views/01_vw_capacity_report.sql
```

### 3. Agendar a coleta (opcional)
Execute `job/01_create_agent_job.sql` para criar um SQL Agent Job
que roda a procedure todo dia às 09:00.

### 4. Configurar o relatório Python

Instale as dependências:
```bash
pip install pyodbc pandas openpyxl python-dotenv
```

Crie o arquivo de credenciais:
```bash
cp python/.env.example python/.env
# edite python/.env com seus dados
```

Execute:
```bash
python python/report.py
```

> **Atenção:** o arquivo `python/.env` contém credenciais e está listado
> no `.gitignore` — ele nunca deve ser commitado.

---

## Como funciona

### Coleta
A procedure gera um snapshot completo a cada execução, registrando
`allocated_mb` / `consumed_mb` por database e `total_mb` / `free_mb` por volume.

### Análise
As queries tratam cada snapshot como um "dia" (`ROW_NUMBER` por ordem de coleta),
independente do intervalo real entre execuções. O crescimento médio diário é
calculado como média dos deltas entre snapshots consecutivos, e a projeção a 90 dias
é `valor_atual + média × 90`.

### Classificação de risco (volume)

| Risco   | Critério                   |
|---------|----------------------------|
| CRÍTICO | Esgotamento em ≤ 30 dias   |
| ATENÇÃO | Esgotamento em 31–60 dias  |
| AVISO   | Esgotamento em 61–90 dias  |
| OK      | > 90 dias ou sem tendência |
