from fastapi import APIRouter, Depends
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/gis", tags=["gis"])


@router.get("/flood-risk-zones")
async def list_flood_risk_zones(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET", "/rest/v1/flood_risk_zones", params={"select": "*", "limit": "100"}
    )
