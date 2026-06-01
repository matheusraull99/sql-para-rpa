# SQL para RPA — Queries, Joins, Procedures (com INPUT/OUTPUT)

Coletânea de **queries SQL essenciais** que aparecem em projetos de RPA reais, com exemplos rodáveis em **PostgreSQL** e **SQL Server**. Foco em:

- `SELECT` + `WHERE` + `JOIN` (INNER, LEFT, RIGHT, FULL) — leitura
- Stored Procedures com parâmetros `INPUT` e `OUTPUT`
- Padrões de **leitura idempotente** pelo bot (CDC simulado, marca-leitura)
- **Escrita auditável** (insert + log de origem)
- Bulk insert via `COPY` (Postgres) / `BULK INSERT` (SQL Server)
- Como o bot Python lê/escreve isso (`psycopg2`, `pyodbc`)

## Estrutura

```
sql/
├── schema/
│   ├── 01_postgres_schema.sql    DDL pra rodar local
│   └── 02_sqlserver_schema.sql   DDL versão SQL Server
├── seeds/
│   └── seed_dados_exemplo.sql
├── queries/
│   ├── 01_select_where.sql
│   ├── 02_joins.sql
│   ├── 03_agregacoes.sql
│   ├── 04_window_functions.sql
│   └── 05_padroes_rpa.sql
├── procedures/
│   ├── proc_get_proxima_transacao.sql   IN/OUT
│   ├── proc_marca_processado.sql        IN
│   └── proc_resumo_diario.sql           OUT
└── views/
    └── vw_jobs_pendentes.sql

python_examples/
├── 01_psycopg2_select.py
├── 02_pyodbc_chama_proc.py
└── 03_bulk_insert.py
```

## Como rodar (Postgres local)

```bash
docker run -d -p 5432:5432 -e POSTGRES_PASSWORD=postgres --name pg postgres:16-alpine
psql -h localhost -U postgres < sql/schema/01_postgres_schema.sql
psql -h localhost -U postgres -d rpa_demo < sql/seeds/seed_dados_exemplo.sql

# Testar:
psql -h localhost -U postgres -d rpa_demo -f sql/queries/02_joins.sql
```

## SELECT + WHERE — fundamentos

`sql/queries/01_select_where.sql`:

```sql
-- 1) Filtro simples
SELECT id, nome, email
FROM clientes
WHERE ativo = true
  AND created_at >= NOW() - INTERVAL '30 days';

-- 2) IN + NOT IN
SELECT * FROM pedidos
WHERE status IN ('pendente', 'processando')
  AND cliente_id NOT IN (SELECT id FROM clientes_bloqueados);

-- 3) LIKE / ILIKE (Postgres case-insensitive)
SELECT * FROM produtos
WHERE nome ILIKE '%notebook%';

-- 4) BETWEEN + datas
SELECT * FROM transacoes
WHERE valor BETWEEN 100 AND 5000
  AND data_transacao::date = CURRENT_DATE;

-- 5) NULL handling (armadilha clássica)
-- ERRADO: WHERE email = NULL          (nunca retorna nada)
-- CERTO:
SELECT * FROM clientes WHERE email IS NULL;
SELECT * FROM clientes WHERE email IS DISTINCT FROM 'sem@email.com';  -- trata NULL
```

## JOINs — os 4 tipos com exemplo prático

`sql/queries/02_joins.sql`:

```sql
-- INNER JOIN: só pedidos COM cliente cadastrado
SELECT p.id, p.valor, c.nome
FROM pedidos p
INNER JOIN clientes c ON c.id = p.cliente_id
WHERE p.status = 'pago';

-- LEFT JOIN: todos os clientes, mesmo sem pedido
SELECT c.id, c.nome, COUNT(p.id) AS qtd_pedidos
FROM clientes c
LEFT JOIN pedidos p ON p.cliente_id = c.id
GROUP BY c.id, c.nome
ORDER BY qtd_pedidos DESC;

-- LEFT JOIN + IS NULL = "achar quem NÃO tem"
-- Clientes que nunca compraram:
SELECT c.* FROM clientes c
LEFT JOIN pedidos p ON p.cliente_id = c.id
WHERE p.id IS NULL;

-- FULL OUTER JOIN: reconciliação entre 2 sistemas
SELECT
    COALESCE(a.id, b.id) AS id,
    a.valor AS valor_sistema_a,
    b.valor AS valor_sistema_b,
    CASE
        WHEN a.id IS NULL THEN 'so em B'
        WHEN b.id IS NULL THEN 'so em A'
        WHEN a.valor <> b.valor THEN 'divergente'
        ELSE 'ok'
    END AS situacao
FROM extrato_sistema_a a
FULL OUTER JOIN extrato_sistema_b b ON a.id = b.id;

-- JOIN multi-tabela: pedido + cliente + endereço
SELECT
    p.id, p.valor, c.nome, e.cidade, e.uf
FROM pedidos p
INNER JOIN clientes  c ON c.id = p.cliente_id
INNER JOIN enderecos e ON e.cliente_id = c.id
WHERE e.principal = true
  AND p.data_pedido >= '2025-01-01';
```

## Stored Procedure com INPUT e OUTPUT

`sql/procedures/proc_get_proxima_transacao.sql` (SQL Server — sintaxe explícita IN/OUT):

```sql
CREATE OR ALTER PROCEDURE dbo.sp_get_proxima_transacao
    @p_bot_name       NVARCHAR(60),                       -- INPUT
    @p_transacao_id   BIGINT       OUTPUT,                -- OUTPUT
    @p_payload        NVARCHAR(MAX) OUTPUT,               -- OUTPUT
    @p_encontrou      BIT          OUTPUT                 -- OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        -- SELECT FOR UPDATE em SQL Server = WITH (UPDLOCK, READPAST)
        SELECT TOP 1
               @p_transacao_id = id,
               @p_payload      = payload
        FROM dbo.rpa_queue WITH (UPDLOCK, READPAST)
        WHERE bot_name = @p_bot_name
          AND status   = 'PENDING'
        ORDER BY created_at;

        IF @p_transacao_id IS NULL
        BEGIN
            SET @p_encontrou = 0;
            COMMIT TRANSACTION;
            RETURN 0;
        END

        UPDATE dbo.rpa_queue
           SET status = 'RUNNING', started_at = SYSUTCDATETIME()
         WHERE id = @p_transacao_id;

        SET @p_encontrou = 1;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
```

Versão **PostgreSQL** (com `OUT` params):

```sql
CREATE OR REPLACE FUNCTION sp_get_proxima_transacao(
    IN  p_bot_name      TEXT,
    OUT o_transacao_id  BIGINT,
    OUT o_payload       JSONB,
    OUT o_encontrou     BOOLEAN
) AS $$
BEGIN
    SELECT id, payload
      INTO o_transacao_id, o_payload
      FROM rpa_queue
     WHERE bot_name = p_bot_name AND status = 'PENDING'
     ORDER BY created_at
     LIMIT 1
     FOR UPDATE SKIP LOCKED;     -- equivalente Postgres do READPAST

    IF o_transacao_id IS NULL THEN
        o_encontrou := false;
        RETURN;
    END IF;

    UPDATE rpa_queue SET status='RUNNING', started_at=NOW()
     WHERE id = o_transacao_id;
    o_encontrou := true;
END;
$$ LANGUAGE plpgsql;
```

`FOR UPDATE SKIP LOCKED` (Postgres) e `WITH (UPDLOCK, READPAST)` (SQL Server) são **a chave** pra múltiplos workers consumirem a fila sem conflito.

## Bot Python lê via psycopg2

`python_examples/01_psycopg2_select.py`:

```python
import psycopg2, json

conn = psycopg2.connect(
    host="localhost", dbname="rpa_demo", user="postgres", password="postgres"
)
with conn.cursor() as cur:
    # Função (Postgres) — IN/OUT
    cur.execute("SELECT * FROM sp_get_proxima_transacao(%s)", ("consulta_inss",))
    transacao_id, payload, encontrou = cur.fetchone()
    conn.commit()

    if not encontrou:
        print("Fila vazia")
    else:
        print(f"Processando id={transacao_id} payload={payload}")
        # ... bot faz o trabalho ...
        cur.execute(
            "UPDATE rpa_queue SET status=%s, finished_at=NOW() WHERE id=%s",
            ("OK", transacao_id),
        )
        conn.commit()
conn.close()
```

`python_examples/02_pyodbc_chama_proc.py` (SQL Server):

```python
import pyodbc

cnxn = pyodbc.connect(
    "DRIVER={ODBC Driver 18 for SQL Server};SERVER=localhost;"
    "DATABASE=rpa_demo;UID=sa;PWD=...;Encrypt=no"
)
cur = cnxn.cursor()

# Parâmetros OUTPUT precisam ser declarados com placeholder + .set_input_sizes ou
# usar SQL com OUTPUT clause:
sql = """
DECLARE @tid BIGINT, @payload NVARCHAR(MAX), @ok BIT;
EXEC dbo.sp_get_proxima_transacao
    @p_bot_name = ?,
    @p_transacao_id = @tid OUTPUT,
    @p_payload      = @payload OUTPUT,
    @p_encontrou    = @ok OUTPUT;
SELECT @tid, @payload, @ok;
"""
cur.execute(sql, "consulta_inss")
tid, payload, ok = cur.fetchone()
cnxn.commit()
print(f"tid={tid} payload={payload} ok={ok}")
```

## Padrões RPA comuns

`sql/queries/05_padroes_rpa.sql`:

```sql
-- 1) Marca-leitura: bot lê só o que não viu
SELECT * FROM novos_eventos
WHERE id > (SELECT COALESCE(MAX(ultimo_id_processado), 0)
            FROM rpa_watermarks WHERE bot_name = 'meu_bot')
ORDER BY id
LIMIT 100;

-- depois de processar:
INSERT INTO rpa_watermarks (bot_name, ultimo_id_processado, atualizado_em)
VALUES ('meu_bot', :max_id_processado, NOW())
ON CONFLICT (bot_name) DO UPDATE
   SET ultimo_id_processado = EXCLUDED.ultimo_id_processado,
       atualizado_em        = EXCLUDED.atualizado_em;

-- 2) Idempotência por hash
-- Não insere duplicado mesmo se o bot rodar 2x
INSERT INTO rpa_resultados (job_id, payload_hash, dados)
VALUES (:job_id, :hash, :dados::jsonb)
ON CONFLICT (payload_hash) DO NOTHING;

-- 3) Histórico de cada execução (audit trail)
INSERT INTO rpa_execucoes_audit (job_id, bot_version, started_at, finished_at, status, error)
SELECT :job_id, :ver, :started, NOW(),
       CASE WHEN :error IS NULL THEN 'OK' ELSE 'FAIL' END,
       :error;

-- 4) Resumo diário (window function)
SELECT
    date_trunc('day', finished_at) AS dia,
    bot_name,
    COUNT(*) AS total,
    SUM(CASE WHEN status='OK' THEN 1 ELSE 0 END) AS ok,
    AVG(EXTRACT(EPOCH FROM finished_at - started_at)) AS duracao_media_s
FROM rpa_execucoes_audit
WHERE finished_at >= NOW() - INTERVAL '7 days'
GROUP BY 1, 2
ORDER BY 1 DESC, bot_name;
```

## Performance — armadilhas

1. **NUNCA `SELECT *` em tabela grande**. Sempre lista colunas necessárias.
2. **Índice em `bot_name + status`** se tiver milhares de items na queue.
3. **`LIMIT` + `OFFSET` é ruim em offsets grandes** — use keyset pagination (`WHERE id > :last_id ORDER BY id LIMIT 100`).
4. **`OR` no WHERE quebra índice** — frequentemente reescrever com `UNION ALL`.
5. **`LIKE '%abc%'`** não usa índice B-tree. Pra busca textual, criar índice GIN (Postgres) ou full-text (SQL Server).

## Schema base

`sql/schema/01_postgres_schema.sql` cria:

```sql
clientes (id, nome, email, cpf, ativo, created_at)
enderecos (id, cliente_id, cidade, uf, principal)
pedidos (id, cliente_id, valor, status, data_pedido)
extrato_sistema_a (id, valor)
extrato_sistema_b (id, valor)
rpa_queue (id, bot_name, status, payload, created_at, started_at, finished_at)
rpa_watermarks (bot_name PK, ultimo_id_processado, atualizado_em)
rpa_resultados (id, job_id, payload_hash UNIQUE, dados)
rpa_execucoes_audit (id, job_id, bot_version, started_at, finished_at, status, error)
```

Com `seed_dados_exemplo.sql` populando ~100 linhas de cada pra rodar todas as queries.
