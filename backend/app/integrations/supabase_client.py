from typing import Any
import httpx
from fastapi import HTTPException
from app.core.config import get_settings


class SupabaseProxyClient:
    """Thin async HTTP client forwarding caller JWTs to Supabase PostgREST/RPC/Auth.

    Never uses a service-role key. Every request runs under the authenticated
    user's PostgreSQL RLS context.
    """

    def __init__(self, bearer_token: str | None = None) -> None:
        self.settings = get_settings()
        self.bearer_token = bearer_token

    def _headers(self, prefer: str | None = None) -> dict[str, str]:
        if not self.settings.supabase_url or not self.settings.supabase_anon_key:
            raise HTTPException(
                status_code=503,
                detail="Supabase URL or anon key not configured on backend",
            )
        headers = {
            "apikey": self.settings.supabase_anon_key,
            "Content-Type": "application/json",
        }
        if self.bearer_token:
            headers["Authorization"] = f"Bearer {self.bearer_token}"
        if prefer:
            headers["Prefer"] = prefer
        return headers

    async def request(
        self,
        method: str,
        path: str,
        *,
        params: dict[str, Any] | None = None,
        json_body: Any = None,
        prefer: str | None = None,
    ) -> Any:
        url = f"{self.settings.supabase_url}{path}"
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.request(
                method,
                url,
                headers=self._headers(prefer=prefer),
                params=params,
                json=json_body,
            )
        if resp.status_code >= 400:
            mapped_status = resp.status_code
            try:
                detail = resp.json()
                if isinstance(detail, dict):
                    code = detail.get("code")
                    if code == "P0002":
                        mapped_status = 404
                    elif code == "40901":
                        mapped_status = 409
            except Exception:
                detail = resp.text or f"Upstream Supabase error ({resp.status_code})"
            raise HTTPException(status_code=mapped_status, detail=detail)
        if not resp.text:
            return None
        return resp.json()

    async def rpc(self, fn_name: str, payload: dict[str, Any]) -> Any:
        return await self.request("POST", f"/rest/v1/rpc/{fn_name}", json_body=payload)
