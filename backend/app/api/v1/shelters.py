from typing import Any
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/shelters", tags=["shelters"])


class NearbySheltersRequest(BaseModel):
    lat: float = Field(..., ge=-90, le=90)
    lng: float = Field(..., ge=-180, le=180)
    radius_km: float = Field(default=25.0, gt=0, le=500)


class CreateShelterRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=200)
    description: str = Field(default="", max_length=1000)
    address: str = Field(..., min_length=2, max_length=400)
    district: str = Field(default="Kollam", max_length=100)
    latitude: float = Field(..., ge=-90, le=90)
    longitude: float = Field(..., ge=-180, le=180)
    max_capacity: int = Field(..., gt=0)
    current_occupancy: int = Field(default=0, ge=0)
    amenities: list[str] = Field(default_factory=list)
    resources: list[str] = Field(default_factory=list)
    has_medical: bool = False
    pets_allowed: bool = False
    phone: str = Field(default="", max_length=50)
    contact_name: str = Field(default="", max_length=150)
    intake_note: str = Field(default="", max_length=500)
    critical_note: str = Field(default="", max_length=500)
    operational_status: str | None = None
    is_active: bool = True


class UpdateShelterRequest(BaseModel):
    name: str | None = None
    description: str | None = None
    address: str | None = None
    district: str | None = None
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    max_capacity: int | None = Field(default=None, gt=0)
    current_occupancy: int | None = Field(default=None, ge=0)
    amenities: list[str] | None = None
    resources: list[str] | None = None
    has_medical: bool | None = None
    pets_allowed: bool | None = None
    phone: str | None = None
    contact_name: str | None = None
    intake_note: str | None = None
    critical_note: str | None = None
    operational_status: str | None = None
    is_active: bool | None = None


class ShelterOccupancyUpdate(BaseModel):
    current_occupancy: int = Field(..., ge=0)
    operational_status: str | None = None


class ToggleShelterActiveRequest(BaseModel):
    is_active: bool


@router.get("")
async def list_shelters(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET", "/rest/v1/shelters", params={"select": "*", "order": "updated_at.desc"}
    )


@router.post("/nearby")
async def nearby_shelters(
    payload: NearbySheltersRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "nearby_shelters",
        {
            "p_lat": payload.lat,
            "p_lng": payload.lng,
            "p_radius_km": payload.radius_km,
        },
    )


@router.get("/{shelter_id}")
async def get_shelter(shelter_id: str, token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    rows = await client.request(
        "GET",
        "/rest/v1/shelters",
        params={"select": "*", "id": f"eq.{shelter_id}", "limit": "1"},
    )
    if not rows:
        raise HTTPException(status_code=404, detail="Shelter not found")
    return rows[0]


@router.post("", status_code=201)
async def create_shelter(
    payload: CreateShelterRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "create_shelter",
        {
            "p_name": payload.name.strip(),
            "p_description": payload.description.strip(),
            "p_address": payload.address.strip(),
            "p_district": payload.district.strip() or "Kollam",
            "p_latitude": payload.latitude,
            "p_longitude": payload.longitude,
            "p_max_capacity": payload.max_capacity,
            "p_current_occupancy": payload.current_occupancy,
            "p_amenities": payload.amenities,
            "p_resources": payload.resources,
            "p_has_medical": payload.has_medical,
            "p_pets_allowed": payload.pets_allowed,
            "p_phone": payload.phone.strip(),
            "p_contact_name": payload.contact_name.strip(),
            "p_intake_note": payload.intake_note.strip(),
            "p_critical_note": payload.critical_note.strip(),
            "p_operational_status": payload.operational_status,
            "p_is_active": payload.is_active,
        },
    )


@router.patch("/{shelter_id}")
async def update_shelter(
    shelter_id: str,
    payload: UpdateShelterRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    rpc_body: dict[str, Any] = {
        "p_shelter_id": shelter_id,
        "p_name": payload.name.strip() if payload.name is not None else None,
        "p_description": payload.description.strip() if payload.description is not None else None,
        "p_address": payload.address.strip() if payload.address is not None else None,
        "p_district": payload.district.strip() if payload.district is not None else None,
        "p_latitude": payload.latitude,
        "p_longitude": payload.longitude,
        "p_max_capacity": payload.max_capacity,
        "p_current_occupancy": payload.current_occupancy,
        "p_amenities": payload.amenities,
        "p_resources": payload.resources,
        "p_has_medical": payload.has_medical,
        "p_pets_allowed": payload.pets_allowed,
        "p_phone": payload.phone.strip() if payload.phone is not None else None,
        "p_contact_name": payload.contact_name.strip() if payload.contact_name is not None else None,
        "p_intake_note": payload.intake_note.strip() if payload.intake_note is not None else None,
        "p_critical_note": payload.critical_note.strip() if payload.critical_note is not None else None,
        "p_operational_status": payload.operational_status,
        "p_is_active": payload.is_active,
    }
    return await client.rpc("update_shelter", rpc_body)


@router.post("/{shelter_id}/occupancy")
async def update_shelter_occupancy(
    shelter_id: str,
    payload: ShelterOccupancyUpdate,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "update_shelter_occupancy",
        {
            "p_shelter_id": shelter_id,
            "p_current_occupancy": payload.current_occupancy,
            "p_operational_status": payload.operational_status,
        },
    )


@router.post("/{shelter_id}/toggle-active")
async def toggle_shelter_active(
    shelter_id: str,
    payload: ToggleShelterActiveRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "toggle_shelter_active",
        {
            "p_shelter_id": shelter_id,
            "p_is_active": payload.is_active,
        },
    )
