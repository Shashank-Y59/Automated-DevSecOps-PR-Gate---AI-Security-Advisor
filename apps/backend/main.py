import os
from pathlib import Path
from fastapi import FastAPI, HTTPException
from fastapi.responses import PlainTextResponse
from prometheus_client import Counter, generate_latest, CONTENT_TYPE_LATEST
import psycopg2
from psycopg2.extras import RealDictCursor

ENV = os.getenv("ENV", "production")
ENABLE_CHAOS = os.getenv("ENABLE_CHAOS", "false").lower() == "true"

app = FastAPI(
    title="3-Tier Hardened Backend API",
    docs_url=None if ENV == "production" else "/docs",
    redoc_url=None if ENV == "production" else "/redoc",
    openapi_url=None if ENV == "production" else "/openapi.json",
)

REQUEST_COUNT = Counter(
    "http_requests_total", "Total HTTP Requests", ["method", "endpoint", "status"]
)


def get_db_password() -> str:
    secret_path = Path("/etc/secrets/db/password")
    if secret_path.is_file():
        return secret_path.read_text(encoding="utf-8").strip()
    return os.getenv("DB_PASSWORD", "")


def get_db_connection():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "postgres-service"),
        database=os.getenv("DB_NAME", "ordersdb"),
        user=os.getenv("DB_USER", "appuser"),
        password=get_db_password(),
        connect_timeout=5,
    )


@app.get("/live")
def live():
    # Liveness: is the process up? Does not touch the database.
    return {"status": "alive"}


@app.get("/health")
def health_check():
    # Readiness: can this pod reach the database?
    try:
        get_db_connection().close()
    except psycopg2.Error:
        raise HTTPException(status_code=503, detail="Database unavailable")
    return {"status": "healthy"}


@app.get("/metrics")
def metrics():
    return PlainTextResponse(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/orders")
def list_orders():
    try:
        conn = get_db_connection()
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute("SELECT id, item, quantity, status FROM orders ORDER BY id ASC;")
            rows = cur.fetchall()
        conn.close()
        REQUEST_COUNT.labels(method="GET", endpoint="/orders", status="200").inc()
        return {"orders": rows}
    except Exception:
        REQUEST_COUNT.labels(method="GET", endpoint="/orders", status="500").inc()
        raise HTTPException(status_code=500, detail="Database query failed")


@app.post("/chaos/error")
def trigger_chaos_error():
    if not ENABLE_CHAOS:
        raise HTTPException(status_code=404, detail="Not found")
    REQUEST_COUNT.labels(method="GET", endpoint="/chaos/error", status="500").inc()
    raise HTTPException(status_code=500, detail="Simulated failure")
