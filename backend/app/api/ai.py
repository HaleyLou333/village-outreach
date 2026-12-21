"""Authenticated, advisory-only AI suggestions."""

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

    return SuggestionResponse(
        category="PENDING",
        recommendation_type="PENDING",
        priority_hint="PENDING",
    )
