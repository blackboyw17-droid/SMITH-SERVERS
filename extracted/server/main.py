from fastapi import FastAPI, Depends, HTTPException
from .config import settings
from .security import require_owner
from .schemas import AIPolicy, StatusResponse
from .ai_provider_manager import ai_manager

app = FastAPI(
    title=settings.app_name,
    version="0.1.0",
    description="Private, owner-controlled SMITH server foundation.",
    docs_url="/docs" if settings.app_env != "production" else None,
    redoc_url=None,
)

@app.get("/health")
async def health():
    return {"status": "ok", "service": "smith-private-server"}

@app.get("/v1/server/status", response_model=StatusResponse, dependencies=[Depends(require_owner)])
async def server_status():
    return StatusResponse(
        name=settings.app_name,
        environment=settings.app_env,
        status="online",
        ai_mode=ai_manager.policy.mode,
        ai_provider=ai_manager.policy.provider,
    )

@app.get("/v1/settings/ai", dependencies=[Depends(require_owner)])
async def get_ai_policy():
    return ai_manager.status()

@app.put("/v1/settings/ai", dependencies=[Depends(require_owner)])
async def update_ai_policy(policy: AIPolicy):
    try:
        return ai_manager.update_policy(policy).model_dump()
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
