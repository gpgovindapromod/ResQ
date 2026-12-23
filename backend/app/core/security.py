from fastapi import Header, HTTPException, status


def get_bearer_token(authorization: str | None = Header(default=None)) -> str:
    """Extract and validate presence of a Supabase JWT Bearer token.

    PostgreSQL RLS and SECURITY DEFINER RPCs remain the authoritative
    identity, role, and organization enforcement boundary.
    """
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing or invalid Bearer token",
        )
    token = authorization[7:].strip()
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Empty Bearer token",
        )
    return token
