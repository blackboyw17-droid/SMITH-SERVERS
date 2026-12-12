from .config import settings
from .schemas import AIPolicy

# Deliberately no provider SDKs and no automatic fallback.
# Add a local model adapter or an explicitly approved provider only after owner configuration.
BLOCKED_PROVIDER_NAMES = {
    "gemini 4 hydrogen",
    "gemini 3.5 flash",
    "gemini flash",
    "gemini flash lite",
}

class AIProviderManager:
    def __init__(self):
        self.policy = AIPolicy(
            mode=settings.ai_mode,
            provider=settings.ai_provider,
            auto_switch=False,
            allowed_providers=[],
        )

    def update_policy(self, policy: AIPolicy) -> AIPolicy:
        provider = policy.provider.strip().lower()
        if provider in BLOCKED_PROVIDER_NAMES:
            raise ValueError("This provider is blocked by the owner policy.")
        if policy.auto_switch:
            raise ValueError("Automatic provider switching is disabled.")
        if policy.mode == "disabled" and policy.provider != "none":
            raise ValueError("Disabled AI mode must use provider 'none'.")
        self.policy = policy
        return self.policy

    def status(self) -> dict:
        return self.policy.model_dump()

ai_manager = AIProviderManager()
