from typing import Any
from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from app.core.security import get_bearer_token
from app.integrations.supabase_client import SupabaseProxyClient

router = APIRouter(prefix="/volunteers", tags=["volunteers"])


class ClaimTaskRequest(BaseModel):
    client_request_id: str = Field(..., min_length=1, max_length=128)


class TransitionTaskRequest(BaseModel):
    action: str = Field(..., pattern="^(accept|reject|start|progress|complete|cancel)$")
    client_request_id: str = Field(..., min_length=1, max_length=128)
    note: str = Field(default="", max_length=500)


@router.get("/profiles")
async def list_volunteer_profiles(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET", "/rest/v1/volunteer_profiles", params={"select": "*", "limit": "100"}
    )


@router.get("/tasks")
async def list_volunteer_tasks(token: str = Depends(get_bearer_token)):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "GET",
        "/rest/v1/volunteer_tasks",
        params={"select": "*", "order": "created_at.desc", "limit": "100"},
    )


@router.post("/tasks")
async def create_volunteer_task(
    payload: dict[str, Any],
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.request(
        "POST",
        "/rest/v1/volunteer_tasks",
        json_body=payload,
        prefer="return=representation",
    )


@router.post("/tasks/{task_id}/claim")
async def claim_volunteer_task(
    task_id: str,
    payload: ClaimTaskRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "claim_volunteer_task",
        {"p_task_id": task_id, "p_client_request_id": payload.client_request_id},
    )


@router.post("/tasks/{task_id}/transition")
async def transition_volunteer_task(
    task_id: str,
    payload: TransitionTaskRequest,
    token: str = Depends(get_bearer_token),
):
    client = SupabaseProxyClient(bearer_token=token)
    return await client.rpc(
        "transition_volunteer_task",
        {
            "p_task_id": task_id,
            "p_action": payload.action,
            "p_client_request_id": payload.client_request_id,
            "p_note": payload.note,
        },
    )
