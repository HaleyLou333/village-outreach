from fastapi.testclient import TestClient

from app.main import app


def test_application_startup_health_and_openapi():
    with TestClient(app) as client:
        response = client.get("/health")
        assert response.status_code == 200
        assert response.json() == {"status": "ok"}

        response = client.get("/openapi.json")
        assert response.status_code == 200
        document = response.json()
        paths = document["paths"]
        components = document["components"]["schemas"]
        assert "get" in paths["/health"]

        operations = (
            ("/users/me", "patch", "200"),
            ("/requests", "post", "201"),
            ("/offers", "post", "201"),
            ("/messages", "post", "201"),
            ("/resources", "post", "201"),
            ("/reports", "post", "201"),
        )
        for path, method, status in operations:
            operation = paths[path][method]
            request = operation["requestBody"]["content"]["application/json"]["schema"]
            response = operation["responses"][status]["content"]["application/json"]["schema"]
            for schema in (request, response):
                ref = schema["$ref"]
                prefix = "#/components/schemas/"
                assert ref.startswith(prefix), (method, path, ref)
                assert ref.removeprefix(prefix) in components, (method, path, ref)


def test_health_does_not_need_database_credentials(monkeypatch):
    monkeypatch.delenv("DATABASE_URL", raising=False)
    with TestClient(app) as client:
        assert client.get("/health").status_code == 200
