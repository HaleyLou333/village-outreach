"""Enforce participant access and disclose scores after mutual submission."""

from uuid import UUID

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.models.help_request import HelpRequest
from app.models.rating import RequestRating
from app.schemas.ratings import RatingResponse
from app.services.offers import accepted_offer, locked_request


def rating_partner(session: Session, request: HelpRequest, rater_id: UUID) -> UUID:
    offer = accepted_offer(session, request.id)
    if offer is None or rater_id not in (request.requester_id, offer.helper_id):
        raise HTTPException(403, "Ratings are restricted to the requester and accepted helper.")
    if request.status != "completed":
        raise HTTPException(409, "Ratings are available only for completed requests.")
    return offer.helper_id if rater_id == request.requester_id else request.requester_id


def participant_scores(
    session: Session, request_id: UUID, rater_id: UUID, partner_id: UUID
) -> RatingResponse:
    scores = {
        participant_id: score
        for participant_id, score in session.execute(
            select(RequestRating.rater_id, RequestRating.score).where(
                RequestRating.request_id == request_id,
                RequestRating.rater_id.in_((rater_id, partner_id)),
            )
        )
    }
    return RatingResponse(
        submitted_score=scores.get(rater_id),
        received_score=scores.get(partner_id) if rater_id in scores else None,
    )


def get_rating(session: Session, request_id: UUID, rater_id: UUID) -> RatingResponse:
    request = session.get(HelpRequest, request_id)
    if request is None:
        raise HTTPException(404, "Request not found.")
    partner_id = rating_partner(session, request, rater_id)
    return participant_scores(session, request_id, rater_id, partner_id)


def create_rating(session: Session, request_id: UUID, rater_id: UUID, score: int) -> RatingResponse:
    request = locked_request(session, request_id)
    partner_id = rating_partner(session, request, rater_id)
    inserted = session.scalar(
        insert(RequestRating)
        .values(request_id=request_id, rater_id=rater_id, score=score)
        .on_conflict_do_nothing(index_elements=[RequestRating.request_id, RequestRating.rater_id])
        .returning(RequestRating.score)
    )
    if inserted is None:
        raise HTTPException(409, "You already rated this request.")
    result = participant_scores(session, request_id, rater_id, partner_id)
    session.commit()
    return result
