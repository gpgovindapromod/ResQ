from fastapi import APIRouter, Depends
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/auth", tags=["auth"])


@router.get("/me")
async def get_authenticated_user(token: str = Depends(get_bearer_token)):
    """Verify the caller's Supabase JWT via Supabase Auth and return user info."""
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request("GET", "/auth/v1/user")
