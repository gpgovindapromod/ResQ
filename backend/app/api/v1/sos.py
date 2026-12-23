from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/sos", tags=["sos"])

_SOS_SELECT = (
    "*, requester:profiles!sos_events_user_id_fkey"
    "(id,full_name,phone,emergency_contact,area)"
)


class SubmitSosRequest(BaseModel):
    client_request_id: str = Field(..., min_length=1, max_length=128)
    latitude: float = Field(..., ge=-90, le=90)
    longitude: float = Field(..., ge=-180, le=180)
    locality: str = Field(default="", max_length=250)
    emergency_type: str = Field(..., min_length=1, max_length=64)
    details: str = Field(default="", max_length=1000)
    client_created_at: str | None = None


class SosActionRequest(BaseModel):
    note: str = Field(default="", max_length=500)


class SosDispatchRequest(BaseModel):
    assigned_responder: str | None = None
    responder_label: str = Field(default="", max_length=150)


@router.get("")
async def list_sos(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/sos_events",
        params={
            "select": _SOS_SELECT,
            "order": "created_at.desc",
            "limit": "100",
        },
    )


@router.post("", status_code=201)
async def create_sos(
    payload: SubmitSosRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "submit_sos_event",
        {
            "p_client_request_id": payload.client_request_id,
            "p_latitude": payload.latitude,
            "p_longitude": payload.longitude,
            "p_locality": payload.locality.strip(),
            "p_emergency_type": payload.emergency_type.strip(),
            "p_details": payload.details.strip(),
            "p_client_created_at": payload.client_created_at,
        },
    )


@router.post("/{sos_id}/acknowledge")
async def acknowledge_sos(
    sos_id: str,
    payload: SosActionRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "acknowledge_sos_event", {"p_sos_id": sos_id, "p_note": payload.note}
    )


@router.post("/{sos_id}/dispatch")
async def dispatch_sos(
    sos_id: str,
    payload: SosDispatchRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "dispatch_sos_event",
        {
            "p_sos_id": sos_id,
            "p_assigned_responder": payload.assigned_responder,
            "p_responder_label": payload.responder_label.strip(),
        },
    )


@router.post("/{sos_id}/resolve")
async def resolve_sos(
    sos_id: str,
    payload: SosActionRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "resolve_sos_event", {"p_sos_id": sos_id, "p_note": payload.note}
    )


@router.post("/{sos_id}/cancel")
async def cancel_sos(
    sos_id: str,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    rows = await client.request(
        "PATCH",
        "/rest/v1/sos_events",
        params={"id": f"eq.{sos_id}"},
        json_body={"status": "cancelled"},
        prefer="return=representation",
    )
    if not rows:
        raise HTTPException(status_code=404, detail="SOS event not found or cannot be cancelled")
    return rows[0] if isinstance(rows, list) else rows
