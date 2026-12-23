from typing import Any
from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/ngos", tags=["ngos"])


class RecordDistributionRequest(BaseModel):
    inventory_item_id: str
    quantity: float = Field(..., gt=0)
    shelter_id: str | None = None
    incident_id: str | None = None
    distribution_location: str = Field(default="", max_length=250)
    notes: str = Field(default="", max_length=500)


@router.get("/organizations")
async def list_organizations(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET", "/rest/v1/organizations", params={"select": "*", "limit": "100"}
    )


@router.get("/campaigns")
async def list_campaigns(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/ngo_campaigns",
        params={"select": "*", "order": "created_at.desc", "limit": "100"},
    )


@router.post("/campaigns")
async def create_campaign(
    payload: dict[str, Any],
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "POST",
        "/rest/v1/ngo_campaigns",
        json_body=payload,
        prefer="return=representation",
    )


@router.get("/inventory")
async def list_inventory(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/ngo_inventory_items",
        params={"select": "*", "order": "updated_at.desc", "limit": "100"},
    )


@router.post("/inventory")
async def create_inventory_item(
    payload: dict[str, Any],
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "POST",
        "/rest/v1/ngo_inventory_items",
        json_body=payload,
        prefer="return=representation",
    )


@router.get("/distributions")
async def list_distributions(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/ngo_distributions",
        params={"select": "*", "order": "distributed_at.desc", "limit": "100"},
    )


@router.post("/distributions")
async def record_distribution(
    payload: RecordDistributionRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "record_ngo_distribution",
        {
            "p_inventory_item_id": payload.inventory_item_id,
            "p_quantity": payload.quantity,
            "p_shelter_id": payload.shelter_id,
            "p_incident_id": payload.incident_id,
            "p_distribution_location": payload.distribution_location,
            "p_notes": payload.notes,
        },
    )
