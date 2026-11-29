from app.services.ai_fallback import fallback_response


def test_fallback_response():
    result = fallback_response()

    assert result.category == "NO_SUGGESTION"
    assert result.recommendation_type == "NO_SUGGESTION"
    assert result.priority_hint == "NO_HINT"