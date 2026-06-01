-- =============================================================
-- Os 4 tipos de JOIN com cenário real de RPA
-- =============================================================

-- ------------------------------------------------------------
-- INNER JOIN: só linhas que casam dos dois lados.
-- Cenário: relatório de pedidos pagos com nome do cliente.
-- ------------------------------------------------------------
SELECT p.id, p.valor, p.data_pedido, c.nome
  FROM pedidos  p
  INNER JOIN clientes c ON c.id = p.cliente_id
 WHERE p.status = 'pago'
 ORDER BY p.data_pedido DESC;

-- ------------------------------------------------------------
-- LEFT JOIN: todos da esquerda, com NULL onde não casa.
-- Cenário: lista de clientes com contagem de pedidos (zero também).
-- ------------------------------------------------------------
SELECT c.id, c.nome, COUNT(p.id) AS qtd_pedidos
  FROM clientes c
  LEFT JOIN pedidos p ON p.cliente_id = c.id
 GROUP BY c.id, c.nome
 ORDER BY qtd_pedidos DESC;

-- LEFT JOIN + IS NULL = "achar quem NÃO TEM"
-- Cenário: clientes que nunca compraram nada → input pra campanha
SELECT c.id, c.nome, c.email
  FROM clientes c
  LEFT JOIN pedidos p ON p.cliente_id = c.id
 WHERE p.id IS NULL;

-- ------------------------------------------------------------
-- RIGHT JOIN: idem LEFT, espelhado. Raro na prática (basta trocar a ordem das tabelas).
-- ------------------------------------------------------------
SELECT p.id, c.nome
  FROM clientes c
  RIGHT JOIN pedidos p ON p.cliente_id = c.id;
-- (mostra pedidos órfãos — sem cliente)

-- ------------------------------------------------------------
-- FULL OUTER JOIN: reconciliação entre dois sistemas
-- Cenário: comparar extrato de 2 ERPs e listar divergências
-- ------------------------------------------------------------
SELECT
    COALESCE(a.id, b.id) AS id,
    a.valor AS valor_sistema_a,
    b.valor AS valor_sistema_b,
    CASE
        WHEN a.id IS NULL THEN 'apenas em B'
        WHEN b.id IS NULL THEN 'apenas em A'
        WHEN a.valor <> b.valor THEN 'divergente'
        ELSE 'ok'
    END AS situacao
FROM extrato_sistema_a a
FULL OUTER JOIN extrato_sistema_b b ON a.id = b.id
ORDER BY id;

-- ------------------------------------------------------------
-- JOIN de 3 tabelas
-- ------------------------------------------------------------
SELECT
    p.id, p.valor,
    c.nome,
    e.cidade, e.uf
  FROM pedidos   p
  INNER JOIN clientes  c ON c.id = p.cliente_id
  INNER JOIN enderecos e ON e.cliente_id = c.id AND e.principal = true
 WHERE p.status = 'pago'
   AND p.data_pedido >= CURRENT_DATE - INTERVAL '30 days';

-- ------------------------------------------------------------
-- Anti-join via NOT EXISTS (forma performática quando indexado)
-- ------------------------------------------------------------
SELECT c.* FROM clientes c
WHERE NOT EXISTS (
    SELECT 1 FROM pedidos p WHERE p.cliente_id = c.id
);
