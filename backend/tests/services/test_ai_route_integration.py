import time

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api import ai
from app.auth.dependencies import get_current_user
from app.schemas.ai import SuggestionResponse


def client():
    app = FastAPI()
    app.include_router(ai.router)
    app.dependency_overrides[get_current_user] = lambda: object()
    return TestClient(app)


def test_local_priority_adapter():
    result = client().post('/ai/suggestions', json={'text': 'I am facing eviction and need help this week.'})
    assert result.status_code == 200
    assert result.json() == {'category': 'NO_SUGGESTION', 'recommendation_type': 'NO_SUGGESTION', 'priority_hint': 'TIME_SENSITIVE'}
    assert result.headers['cache-control'] == 'no-store'


def test_redacted_input_only(monkeypatch):
    calls = []
    def suggest(text):
        calls.append(text)
        return SuggestionResponse(category='NO_SUGGESTION', recommendation_type='NO_SUGGESTION', priority_hint='NO_HINT')
    monkeypatch.setattr(ai, 'get_ai_suggestions', suggest)
    assert client().post('/ai/suggestions', json={'text': 'Need food assistance a@example.com'}).status_code == 200
    assert calls == ['Need food assistance [EMAIL]']


def test_blocked_input(monkeypatch):
    calls = []
    monkeypatch.setattr(ai, 'get_ai_suggestions', lambda text: calls.append(text))
    result = client().post('/ai/suggestions', json={'text': 'a@example.com 555-123-4567'})
    assert result.json()['priority_hint'] == 'NO_HINT'
    assert calls == []


def test_provider_error(monkeypatch):
    def fail(text):
        raise RuntimeError('private text')
    monkeypatch.setattr(ai, 'get_ai_suggestions', fail)
    result = client().post('/ai/suggestions', json={'text': 'Need food assistance'})
    assert result.json()['category'] == 'NO_SUGGESTION'
    assert 'private text' not in result.text


def test_timeout(monkeypatch):
    monkeypatch.setattr(ai, 'SUGGESTION_TIMEOUT_SECONDS', 0.01)
    def slow(text):
        time.sleep(0.15)
        return SuggestionResponse(category='FOOD_ASSISTANCE', recommendation_type='NO_SUGGESTION', priority_hint='TIME_SENSITIVE')
    monkeypatch.setattr(ai, 'get_ai_suggestions', slow)
    result = client().post('/ai/suggestions', json={'text': 'Need food assistance'})
    assert result.json()['category'] == 'NO_SUGGESTION'


def test_extra_fields_rejected():
    result = client().post('/ai/suggestions', json={'text': 'Need food assistance', 'profile_id': '123'})
    assert result.status_code == 422
