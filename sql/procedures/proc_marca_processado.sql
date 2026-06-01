-- =============================================================
-- Procedure que marca job como OK ou FAIL — todos parâmetros INPUT
-- =============================================================
CREATE OR REPLACE PROCEDURE sp_marca_processado(
    IN p_transacao_id BIGINT,
    IN p_status       TEXT,
    IN p_error        TEXT DEFAULT NULL
) AS $$
BEGIN
    IF p_status NOT IN ('OK', 'FAIL') THEN
        RAISE EXCEPTION 'Status invalido: %', p_status;
    END IF;

    UPDATE rpa_queue
       SET status      = p_status,
           finished_at = NOW()
     WHERE id = p_transacao_id;

    -- Grava no audit independente do status
    INSERT INTO rpa_execucoes_audit (job_id, started_at, finished_at, status, error)
    SELECT id, started_at, NOW(), p_status, p_error
      FROM rpa_queue
     WHERE id = p_transacao_id;
END;
$$ LANGUAGE plpgsql;

-- Uso:
-- CALL sp_marca_processado(123, 'OK');
-- CALL sp_marca_processado(124, 'FAIL', 'TimeoutError no SAP');
