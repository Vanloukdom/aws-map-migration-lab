"""Application « legacy » migrée vers AWS.

Simule une application métier historiquement hébergée sur Windows Server
et adossée à SQL Server. Elle tourne désormais en conteneur sur ECS Fargate,
avec une base Amazon RDS for SQL Server.
"""

import logging
import os
import re
import socket
from contextlib import asynccontextmanager

import pymssql
from fastapi import FastAPI, HTTPException

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("legacy-app")

DB_HOST = os.getenv("DB_HOST")
DB_PORT = int(os.getenv("DB_PORT", "1433"))
DB_USER = os.getenv("DB_USER")
DB_PASSWORD = os.getenv("DB_PASSWORD")
DB_NAME = os.getenv("DB_NAME", "appdb")
APP_ENV = os.getenv("APP_ENV", "local")
APP_VERSION = os.getenv("APP_VERSION", "dev")

# Le nom de base est injecté dans du SQL : on n'accepte que des caractères sûrs
if not re.fullmatch(r"[A-Za-z0-9_]{1,64}", DB_NAME):
    raise ValueError(f"DB_NAME invalide : {DB_NAME!r}")


def db_configured() -> bool:
    return all([DB_HOST, DB_USER, DB_PASSWORD])


def connect(database: str = DB_NAME):
    return pymssql.connect(
        server=DB_HOST,
        port=DB_PORT,
        user=DB_USER,
        password=DB_PASSWORD,
        database=database,
        login_timeout=5,
        timeout=10,
        autocommit=True,
    )


def init_db() -> None:
    """Crée la base et la table si elles n'existent pas (idempotent)."""
    with connect("master") as conn, conn.cursor() as cur:
        cur.execute(f"IF DB_ID('{DB_NAME}') IS NULL CREATE DATABASE [{DB_NAME}]")
    with connect() as conn, conn.cursor() as cur:
        cur.execute(
            """
            IF OBJECT_ID('dbo.visits', 'U') IS NULL
            CREATE TABLE dbo.visits (
                id INT IDENTITY(1,1) PRIMARY KEY,
                hostname NVARCHAR(255) NOT NULL,
                created_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
            )
            """
        )
    log.info("Base %s prête", DB_NAME)


@asynccontextmanager
async def lifespan(_: FastAPI):
    if db_configured():
        try:
            init_db()
        except Exception as exc:  # l'appli démarre même si la base n'est pas encore joignable
            log.warning("Initialisation de la base impossible : %s", exc)
    else:
        log.info("Aucune base configurée : mode sans base de données")
    yield


app = FastAPI(title="legacy-app", version=APP_VERSION, lifespan=lifespan)


def require_db() -> None:
    if not db_configured():
        raise HTTPException(status_code=503, detail="Base de données non configurée")


@app.get("/")
def info():
    return {
        "app": "legacy-app",
        "version": APP_VERSION,
        "environment": APP_ENV,
        "hostname": socket.gethostname(),
    }


@app.get("/health")
def health():
    """Liveness : utilisé par le health check de l'ALB, ne dépend pas de la base."""
    return {"status": "ok"}


@app.get("/ready")
def ready():
    """Readiness : vérifie que la base répond."""
    require_db()
    try:
        with connect() as conn, conn.cursor() as cur:
            cur.execute("SELECT 1")
            cur.fetchone()
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"Base injoignable : {exc}") from exc
    return {"status": "ready", "database": DB_NAME}


@app.post("/visits", status_code=201)
def add_visit():
    require_db()
    with connect() as conn, conn.cursor() as cur:
        cur.execute("INSERT INTO dbo.visits (hostname) VALUES (%s)", (socket.gethostname(),))
    return {"recorded_by": socket.gethostname()}


@app.get("/visits")
def count_visits():
    require_db()
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM dbo.visits")
        (total,) = cur.fetchone()
    return {"total": total}
