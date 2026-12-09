from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_info():
    body = client.get("/").json()
    assert body["app"] == "legacy-app"
    assert "hostname" in body


def test_visits_without_database_returns_503():
    assert client.get("/visits").status_code == 503
    assert client.post("/visits").status_code == 503
