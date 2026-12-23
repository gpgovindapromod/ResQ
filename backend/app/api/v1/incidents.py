from typing import Any
from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/incidents", tags=["incidents"])


class SubmitIncidentRequest(BaseModel):
    client_request_id: str = Field(..., min_length=1, max_length=128)
    type: str = Field(..., min_length=1, max_length=64)
    title: str = Field(..., min_length=1, max_length=200)
    area: str = Field(..., min_length=1, max_length=200)
    description: str = Field(default="", max_length=2000)
    latitude: float = Field(..., ge=-90, le=90)
    longitude: float = Field(..., ge=-180, le=180)
    severity: str = Field(default="medium", max_length=32)
    image_paths: list[str] = Field(default_factory=list)
    geotag_meta: dict[str, Any] | None = None
    client_created_at: str | None = None


class ReviewIncidentRequest(BaseModel):
    action: str
    assigned_team: str = Field(default="", max_length=150)
    note: str = Field(default="", max_length=500)


@router.get("")
async def list_incidents(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/incidents",
        params={
            "select": "*, reporter:profiles!incidents_reporter_id_fkey(id,full_name,phone,area)",
            "order": "created_at.desc",
            "limit": "100",
        },
    )


@router.post("", status_code=201)
async def submit_incident(
    payload: SubmitIncidentRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "submit_incident_report",
        {
            "p_client_request_id": payload.client_request_id,
            "p_type": payload.type.strip(),
            "p_title": payload.title.strip(),
            "p_area": payload.area.strip(),
            "p_description": payload.description.strip(),
            "p_latitude": payload.latitude,
            "p_longitude": payload.longitude,
            "p_severity": payload.severity,
            "p_image_paths": payload.image_paths,
            "p_geotag_meta": payload.geotag_meta,
            "p_client_created_at": payload.client_created_at,
        },
    )


@router.post("/{incident_id}/review")
async def review_incident(
    incident_id: str,
    payload: ReviewIncidentRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "review_incident_report",
        {
            "p_incident_id": incident_id,
            "p_action": payload.action,
            "p_assigned_team": payload.assigned_team,
            "p_note": payload.note,
        },
    )
