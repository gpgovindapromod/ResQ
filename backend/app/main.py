from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1 import alerts, auth, gis, incidents, ngos, shelters, sos, volunteers
from app.core.config import get_settings

load_dotenv()
settings = get_settings()

app = FastAPI(
    title="ResQ Disaster Relief API",
    version="1.0.0",
    description=(
        "Python + FastAPI backend for ResQ. Forwards caller Supabase JWTs so "
        "PostgreSQL RLS, row locking, idempotency, and audit logging remain authoritative."
    ),
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=list(settings.cors_origins),
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health", tags=["system"])
async def health():
    return {"status": "ok", "env": settings.env}


@app.get("/api/v1/status", tags=["system"])
async def api_status():
    return {
        "status": "ok",
        "env": settings.env,
        "supabase_configured": bool(
            settings.supabase_url and settings.supabase_anon_key
        ),
        "api_version": "v1",
    }


for r in (
    auth.router,
    shelters.router,
    volunteers.router,
    ngos.router,
    incidents.router,
    alerts.router,
    sos.router,
    gis.router,
):
    app.include_router(r, prefix="/api/v1")
