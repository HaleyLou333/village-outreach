"""Authenticated, advisory-only AI suggestions."""

import anyio
from fastapi import APIRouter, Response

from app.api.requests import CurrentUser
from app.schemas.ai import SuggestionRequest, SuggestionResponse
from app.services.ai import get_ai_suggestions
from app.services.ai_fallback import fallback_response
from app.services.ai_privacy import is_safe_for_provider, sanitize_text

router = APIRouter(prefix="/ai", tags=["AI"])
SUGGESTION_TIMEOUT_SECONDS = 5.0


@router.post("/suggestions", response_model=SuggestionResponse)
async def get_suggestions(
    data: SuggestionRequest, user: CurrentUser, response: Response
) -> SuggestionResponse:
    response.headers["Cache-Control"] = "no-store"
    sanitized = sanitize_text(data.text)
    if not is_safe_for_provider(sanitized):
        return fallback_response()
    try:
        with anyio.fail_after(SUGGESTION_TIMEOUT_SECONDS):
            return await anyio.to_thread.run_sync(
                get_ai_suggestions, sanitized, abandon_on_cancel=True
            )
    except Exception:
        # Do not log exception messages or request text: either may contain PII.
        return fallback_response()
