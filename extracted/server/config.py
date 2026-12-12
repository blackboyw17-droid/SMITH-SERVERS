from pydantic_settings import BaseSettings, SettingsConfigDict

class Settings(BaseSettings):
    app_name: str = "SMITH PRIVATE SERVER"
    app_env: str = "development"
    host: str = "0.0.0.0"
    port: int = 8000
    owner_api_key: str
    app_secret: str
    database_url: str
    redis_url: str = "redis://redis:6379/0"
    ai_mode: str = "disabled"
    ai_provider: str = "none"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

settings = Settings()
