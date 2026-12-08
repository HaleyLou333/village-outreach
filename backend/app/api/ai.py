from fastapi import APIRouter

from app.api.requests import CurrentUser, DatabaseSession
from app.schemas.ai import (
    SuggestionRequest,
    SuggestionResponse,
)
from app.services.ai_privacy import (
    sanitize_text,
    is_safe_for_provider,
)
from app.services.ai_fallback import fallback_response



router = APIRouter(
    prefix="/ai",
    tags=["AI"],
)


@router.post(
    "/suggestions",
    response_model=SuggestionResponse,
)
def get_suggestions(
        data: SuggestionRequest,
        user: CurrentUser,
        session: DatabaseSession,
):
    sanitized_text = sanitize_text(data.text)

    # Future provider call will use sanitized_text
    if not is_safe_for_provider(sanitized_text):
        return fallback_response()

    text = sanitized_text.lower()

    if any(word in text for word in ["food", "groceries", "hungry"]):
        return SuggestionResponse(
            category="FOOD_ASSISTANCE",
            recommendation_type="RESOURCE_MATCH",
            priority_hint="standard",
        )

    if any(word in text for word in ["ride", "car", "transportation", "bus"]):
        return SuggestionResponse(
            category="TRANSPORTATION",
            recommendation_type="RESOURCE_MATCH",
            priority_hint="standard",
        )

    if any(word in text for word in ["child", "babysit", "daycare"]):
        return SuggestionResponse(
            category="CHILDCARE",
            recommendation_type="RESOURCE_MATCH",
            priority_hint="standard",
        )

    return SuggestionResponse(
        category="LOCAL_SERVICES",
        recommendation_type="RESOURCE_MATCH",
        priority_hint="standard",
    )