-- =============================================================
-- Versão PostgreSQL: function com IN e OUT params
-- =============================================================
CREATE OR REPLACE FUNCTION sp_get_proxima_transacao(
    IN  p_bot_name      TEXT,
    OUT o_transacao_id  BIGINT,
    OUT o_payload       JSONB,
    OUT o_encontrou     BOOLEAN
) AS $$
BEGIN
    -- FOR UPDATE SKIP LOCKED permite N workers consumirem em paralelo
    SELECT id, payload
      INTO o_transacao_id, o_payload
      FROM rpa_queue
     WHERE bot_name = p_bot_name
       AND status   = 'PENDING'
     ORDER BY created_at
     LIMIT 1
     FOR UPDATE SKIP LOCKED;

    IF o_transacao_id IS NULL THEN
        o_encontrou := false;
        RETURN;
    END IF;

    UPDATE rpa_queue
       SET status = 'RUNNING', started_at = NOW()
     WHERE id = o_transacao_id;

    o_encontrou := true;
END;
$$ LANGUAGE plpgsql;

-- Uso:
-- SELECT * FROM sp_get_proxima_transacao('consulta_inss');
