from fastapi import APIRouter

from app.api.requests import CurrentUser, DatabaseSession
from app.schemas.ai import (
    SuggestionRequest,
    SuggestionResponse,
)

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
    return SuggestionResponse(
        category="NO_SUGGESTION",
        recommendation_type="NO_SUGGESTION",
        priority_hint="NO_HINT",
    )
