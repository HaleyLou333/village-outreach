from app.schemas.ai import SuggestionResponse


def fallback_response() -> SuggestionResponse:
    """
    Return a safe response when AI suggestions are
    unavailable, blocked, or fail validation.
    """

    return SuggestionResponse(
        category="NO_SUGGESTION",
        recommendation_type="NO_SUGGESTION",
        priority_hint="NO_HINT",
    )

def timeout_fallback_response() -> SuggestionResponse:
    return fallback_response()