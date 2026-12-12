import secrets
from fastapi import Header, HTTPException, status
from .config import settings

async def require_owner(x_owner_key: str | None = Header(default=None)):
    if not x_owner_key or not secrets.compare_digest(x_owner_key, settings.owner_api_key):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Owner authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return True
