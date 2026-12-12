import json
import logging
import shutil
import time
from datetime import datetime, timezone
from uuid import uuid4

import psutil
from fastapi import FastAPI, Depends, HTTPException, Request
from .config import settings
from .security import require_owner
from .schemas import AIPolicy, StatusResponse
from .ai_provider_manager import ai_manager


class JsonFormatter(logging.Formatter):
    def format(self, record):
        payload = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        payload.update(getattr(record, "fields", {}))
        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)
        return json.dumps(payload, ensure_ascii=False, separators=(",", ":"))


handler = logging.StreamHandler()
handler.setFormatter(JsonFormatter())
root_logger = logging.getLogger()
root_logger.handlers = [handler]
root_logger.setLevel(logging.INFO)
for logger_name in ("uvicorn", "uvicorn.error", "uvicorn.access"):
    uvicorn_logger = logging.getLogger(logger_name)
    uvicorn_logger.handlers = []
    uvicorn_logger.propagate = True

logger = logging.getLogger("smith.api")
process = psutil.Process()
started_at = time.monotonic()

app = FastAPI(
    title=settings.app_name,
    version="0.1.0",
    description="Private, owner-controlled SMITH server foundation.",
    docs_url="/docs" if settings.app_env != "production" else None,
    redoc_url=None,
)


@app.middleware("http")
async def log_requests(request: Request, call_next):
    request_id = uuid4().hex
    started = time.perf_counter()
    status_code = 500
    try:
        response = await call_next(request)
        status_code = response.status_code
        response.headers["X-Request-ID"] = request_id
        return response
    except Exception:
        logger.exception(
            "request_failed",
            extra={
                "fields": {
                    "request_id": request_id,
                    "method": request.method,
                    "path": request.url.path,
                }
            },
        )
        raise
    finally:
        logger.info(
            "http_request",
            extra={
                "fields": {
                    "request_id": request_id,
                    "method": request.method,
                    "path": request.url.path,
                    "status_code": status_code,
                    "duration_ms": round((time.perf_counter() - started) * 1000, 2),
                }
            },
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


@app.get(
    "/v1/server/metrics",
    dependencies=[Depends(require_owner)],
)
async def server_metrics():
    memory = process.memory_info()
    filesystem = shutil.disk_usage("/")
    return {
        "scope": "api_container",
        "uptime_seconds": round(time.monotonic() - started_at, 2),
        "api_process": {
            "cpu_percent_since_last_sample": process.cpu_percent(interval=None),
            "memory_rss_bytes": memory.rss,
            "memory_vms_bytes": memory.vms,
        },
        "container_root_filesystem": {
            "total_bytes": filesystem.total,
            "used_bytes": filesystem.used,
            "free_bytes": filesystem.free,
            "usage_percent": round(filesystem.used / filesystem.total * 100, 2),
        },
    }


@app.get("/v1/settings/ai", dependencies=[Depends(require_owner)])
async def get_ai_policy():
    return ai_manager.status()

@app.put("/v1/settings/ai", dependencies=[Depends(require_owner)])
async def update_ai_policy(policy: AIPolicy):
    try:
        return ai_manager.update_policy(policy).model_dump()
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
