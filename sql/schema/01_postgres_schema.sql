-- =============================================================
-- Schema PostgreSQL para os exemplos. Rode antes dos seeds.
-- =============================================================

DROP DATABASE IF EXISTS rpa_demo;
CREATE DATABASE rpa_demo;
\c rpa_demo;

CREATE TABLE clientes (
    id          BIGSERIAL PRIMARY KEY,
    nome        TEXT NOT NULL,
    email       TEXT UNIQUE,
    cpf         CHAR(11) UNIQUE,
    ativo       BOOLEAN DEFAULT true,
    created_at  TIMESTAMP DEFAULT NOW()
);

CREATE TABLE enderecos (
    id          BIGSERIAL PRIMARY KEY,
    cliente_id  BIGINT REFERENCES clientes(id) ON DELETE CASCADE,
    cidade      TEXT,
    uf          CHAR(2),
    principal   BOOLEAN DEFAULT false
);

CREATE TABLE pedidos (
    id          BIGSERIAL PRIMARY KEY,
    cliente_id  BIGINT REFERENCES clientes(id),
    valor       NUMERIC(12,2) NOT NULL CHECK (valor > 0),
    status      TEXT NOT NULL CHECK (status IN ('pendente','pago','cancelado')),
    data_pedido DATE NOT NULL
);
CREATE INDEX ix_pedidos_cliente_status ON pedidos(cliente_id, status);

CREATE TABLE extrato_sistema_a (id BIGINT PRIMARY KEY, valor NUMERIC(12,2));
CREATE TABLE extrato_sistema_b (id BIGINT PRIMARY KEY, valor NUMERIC(12,2));

CREATE TABLE rpa_queue (
    id          BIGSERIAL PRIMARY KEY,
    bot_name    TEXT NOT NULL,
    status      TEXT NOT NULL CHECK (status IN ('PENDING','RUNNING','OK','FAIL')),
    payload     JSONB,
    created_at  TIMESTAMP DEFAULT NOW(),
    started_at  TIMESTAMP,
    finished_at TIMESTAMP
);
CREATE INDEX ix_queue_bot_status ON rpa_queue(bot_name, status);

CREATE TABLE rpa_watermarks (
    bot_name              TEXT PRIMARY KEY,
    ultimo_id_processado  BIGINT NOT NULL DEFAULT 0,
    atualizado_em         TIMESTAMP DEFAULT NOW()
);

CREATE TABLE rpa_resultados (
    id           BIGSERIAL PRIMARY KEY,
    job_id       BIGINT,
    payload_hash TEXT UNIQUE,
    dados        JSONB,
    criado_em    TIMESTAMP DEFAULT NOW()
);

CREATE TABLE rpa_execucoes_audit (
    id           BIGSERIAL PRIMARY KEY,
    job_id       BIGINT,
    bot_version  TEXT,
    started_at   TIMESTAMP,
    finished_at  TIMESTAMP,
    status       TEXT,
    error        TEXT
);
