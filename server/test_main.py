"""Run with: pip install -r requirements.txt httpx pytest && pytest"""
from fastapi.testclient import TestClient

from main import VERSION, app

client = TestClient(app)


def test_health_matches_what_the_ios_client_decodes():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok", "version": VERSION}


def test_nothing_else_is_exposed_yet():
    assert client.get("/matches").status_code == 404
