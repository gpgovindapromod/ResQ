from typing import Any
from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, Field
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/alerts", tags=["alerts"])

_OUTBOX_SAFE_SELECT = (
    "id,alert_id,event_type,status,attempt_count,accepted_count,failed_count,last_error"
)


class ActiveAlertsRequest(BaseModel):
    lat: float | None = Field(default=None, ge=-90, le=90)
    lng: float | None = Field(default=None, ge=-180, le=180)
    district: str | None = Field(default=None, max_length=100)
    include_historical: bool = False


class CancelAlertRequest(BaseModel):
    reason: str = Field(..., min_length=1, max_length=500)


@router.get("")
async def list_alerts(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/alerts",
        params={"select": "*", "order": "created_at.desc", "limit": "100"},
    )


@router.post("/active")
async def active_alerts_for_location(
    payload: ActiveAlertsRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "get_active_alerts_for_location",
        {
            "p_lat": payload.lat,
            "p_lng": payload.lng,
            "p_district": payload.district,
            "p_include_historical": payload.include_historical,
        },
    )


@router.get("/outbox")
async def list_alert_outbox(
    limit: int = Query(default=100, ge=1, le=200),
    token: str = Depends(get_bearer_token),
):
    """Authority-only summary projection enforced by PostgreSQL RLS."""
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/alert_notification_outbox",
        params={
            "select": _OUTBOX_SAFE_SELECT,
            "order": "created_at.desc",
            "limit": str(limit),
        },
    )


@router.post("/publish")
async def publish_alert(
    payload: dict[str, Any],
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc("publish_alert", payload)


@router.post("/{alert_id}/cancel")
async def cancel_alert(
    alert_id: str,
    payload: CancelAlertRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "cancel_alert", {"p_alert_id": alert_id, "p_reason": payload.reason}
    )
