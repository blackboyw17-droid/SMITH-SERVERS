import os
os.environ.setdefault("OWNER_API_KEY", "test-owner-key")
os.environ.setdefault("APP_SECRET", "test-app-secret")
os.environ.setdefault("DATABASE_URL", "sqlite:///./test.db")
os.environ.setdefault("REDIS_URL", "redis://localhost:6379/0")

from fastapi.testclient import TestClient
from server.main import app

client = TestClient(app)

def test_health_is_public():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"

def test_status_requires_owner():
    assert client.get("/v1/server/status").status_code == 401

def test_status_accepts_owner():
    response = client.get("/v1/server/status", headers={"X-Owner-Key": "test-owner-key"})
    assert response.status_code == 200
    assert response.json()["status"] == "online"
