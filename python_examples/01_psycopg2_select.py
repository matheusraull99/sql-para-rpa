"""Bot Python lendo da queue via psycopg2 + function com IN/OUT."""
import json
import os
from contextlib import contextmanager

import psycopg2

DB = dict(
    host=os.getenv("PGHOST", "localhost"),
    dbname=os.getenv("PGDATABASE", "rpa_demo"),
    user=os.getenv("PGUSER", "postgres"),
    password=os.getenv("PGPASSWORD", "postgres"),
)


@contextmanager
def conexao():
    conn = psycopg2.connect(**DB)
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def proxima_transacao(bot_name: str) -> dict | None:
    """Chama function PL/pgSQL que retorna OUT params (IN: bot_name)."""
    with conexao() as conn, conn.cursor() as cur:
        cur.execute("SELECT * FROM sp_get_proxima_transacao(%s)", (bot_name,))
        tid, payload, encontrou = cur.fetchone()
        if not encontrou:
            return None
        return {"id": tid, "payload": payload}


def marcar(transacao_id: int, status: str, error: str | None = None) -> None:
    with conexao() as conn, conn.cursor() as cur:
        cur.execute("CALL sp_marca_processado(%s, %s, %s)", (transacao_id, status, error))


def main() -> None:
    transacao = proxima_transacao("consulta_inss")
    if not transacao:
        print("Fila vazia")
        return

    print(f"Processando id={transacao['id']} payload={transacao['payload']}")
    try:
        # ... bot faz o trabalho aqui ...
        marcar(transacao["id"], "OK")
        print("OK")
    except Exception as exc:
        marcar(transacao["id"], "FAIL", str(exc))
        raise


if __name__ == "__main__":
    main()
