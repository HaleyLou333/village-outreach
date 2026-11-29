"""Authenticated mutual ratings for completed requests."""

from uuid import UUID

from fastapi import APIRouter, HTTPException
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.requests import CurrentUser, DatabaseSession
from app.schemas.ratings import RatingCreate, RatingResponse
from app.schemas.requests import RequestError
from app.services.ratings import create_rating, get_rating

router = APIRouter(
    tags=["Ratings"],
    responses={code: {"model": RequestError} for code in [401, 403, 404, 409, 422, 503]},
)


def storage_failure(session: Session) -> HTTPException:
    session.rollback()
    return HTTPException(503, "Ratings are temporarily unavailable.")


@router.get("/requests/{request_id}/ratings", response_model=RatingResponse)
def read_ratings(request_id: UUID, user: CurrentUser, session: DatabaseSession) -> RatingResponse:
    """Show the caller's rating and reveal the received score after both submit."""
    try:
        return get_rating(session, request_id, user.id)
    except SQLAlchemyError:
        raise storage_failure(session) from None


@router.post("/requests/{request_id}/ratings", response_model=RatingResponse, status_code=201)
def post_rating(
    request_id: UUID, data: RatingCreate, user: CurrentUser, session: DatabaseSession
) -> RatingResponse:
    """Rate the other participant once after the request is completed."""
    try:
        return create_rating(session, request_id, user.id, data.score)
    except SQLAlchemyError:
        raise storage_failure(session) from None
