from fastapi import APIRouter

import anyio
from fastapi import APIRouter, Response

from app.api.requests import CurrentUser, DatabaseSession
from app.services.ai_privacy import sanitize_text, is_safe_for_provider
from app.schemas.ai import SuggestionRequest, SuggestionResponse
from app.services.ai import get_ai_suggestions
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

    priority = "standard"

    urgent_keywords = [
        "urgent",
        "emergency",
        "asap",
        "today",
        "tonight",
        "tomorrow",
        "immediately",
        "stranded",
        "eviction",
        "evicted",
        "homeless",
        "no food",
    ]

    if any(word in text for word in urgent_keywords):
        priority = "time_sensitive"

    if any(word in text for word in [
        "food",
        "groceries",
        "hungry",
        "meal",
        "meals",
        "pantry",
    ]):
        return SuggestionResponse(
            category="FOOD_ASSISTANCE",
            recommendation_type="RESOURCE_MATCH",
            priority_hint=priority,
        )

    if any(word in text for word in [
        "ride",
        "rides",
        "car",
        "transportation",
        "bus",
        "gas",
    ]):
        return SuggestionResponse(
            category="TRANSPORTATION",
            recommendation_type="RESOURCE_MATCH",
            priority_hint=priority,
        )

    if any(word in text for word in [
        "child",
        "children",
        "kid",
        "kids",
        "babysit",
        "babysitter",
        "daycare",
    ]):
        return SuggestionResponse(
            category="CHILDCARE",
            recommendation_type="RESOURCE_MATCH",
            priority_hint=priority,
        )

    if any(word in text for word in [
        "clothes",
        "clothing",
        "furniture",
        "donation",
        "donated",
        "toys",
        "blanket",
        "blankets",
    ]):
        return SuggestionResponse(
            category="DONATED_ITEMS",
            recommendation_type="RESOURCE_MATCH",
            priority_hint=priority,
        )

    if any(word in text for word in [
        "delivery",
        "deliver",
        "pickup",
        "pick up",
        "transport item",
    ]):
        return SuggestionResponse(
            category="DELIVERY_HELP",
            recommendation_type="RESOURCE_MATCH",
            priority_hint=priority,
        )

    return SuggestionResponse(
        category="LOCAL_SERVICES",
        recommendation_type="RESOURCE_MATCH",
        priority_hint=priority,
    )