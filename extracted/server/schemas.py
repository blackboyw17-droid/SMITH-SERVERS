from pydantic import BaseModel, Field

class AIPolicy(BaseModel):
    mode: str = Field(default="disabled", pattern="^(disabled|local|approved_external|hybrid)$")
    provider: str = Field(default="none", max_length=80)
    auto_switch: bool = False
    allowed_providers: list[str] = []

class StatusResponse(BaseModel):
    name: str
    environment: str
    status: str
    ai_mode: str
    ai_provider: str
