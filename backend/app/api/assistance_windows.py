"""Private scheduling between the requester and accepted helper."""

from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, HTTPException, Query, Response
from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.requests import CurrentUser, DatabaseSession, OperationKey
from app.models.assistance_window import AssistanceWindow
from app.models.help_request import HelpRequest
from app.schemas.assistance_windows import AssistanceWindowCreate, AssistanceWindowResponse
from app.schemas.requests import RequestError
from app.services.offers import accepted_offer, locked_request

router = APIRouter(
    prefix="/requests/{request_id}/assistance-windows",
    tags=["Assistance windows"],
    responses={code: {"model": RequestError} for code in [401, 403, 404, 409, 422, 503]},
)


def _storage_failure(session: Session) -> HTTPException:
    session.rollback()
    return HTTPException(503, "Assistance windows are temporarily unavailable.")


def _require_participant(session: Session, request: HelpRequest, user_id: UUID) -> None:
    offer = accepted_offer(session, request.id)
    if offer is None or user_id not in (request.requester_id, offer.helper_id):
        raise HTTPException(403, "Scheduling is restricted to the requester and accepted helper.")


def _require_active(request: HelpRequest) -> None:
    if request.status != "active":
        raise HTTPException(409, "Assistance windows cannot change on a closed request.")


@router.get("", response_model=list[AssistanceWindowResponse])
def get_assistance_windows(
    request_id: UUID,
    user: CurrentUser,
    session: DatabaseSession,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
    offset: Annotated[int, Query(ge=0, le=10000)] = 0,
) -> list[AssistanceWindowResponse]:
    try:
        request = session.get(HelpRequest, request_id)
        if request is None:
            raise HTTPException(404, "Request not found.")
        _require_participant(session, request, user.id)
        rows = session.scalars(
            select(AssistanceWindow)
            .where(AssistanceWindow.request_id == request_id)
            .order_by(AssistanceWindow.created_at, AssistanceWindow.id)
            .limit(limit)
            .offset(offset)
        )
        return [AssistanceWindowResponse.model_validate(row) for row in rows]
    except SQLAlchemyError:
        raise _storage_failure(session) from None


@router.post(
    "",
    response_model=AssistanceWindowResponse,
    status_code=201,
    responses={200: {"model": AssistanceWindowResponse, "description": "Exact proposal retry"}},
)
def propose_assistance_window(
    request_id: UUID,
    data: AssistanceWindowCreate,
    response: Response,
    user: CurrentUser,
    session: DatabaseSession,
    idempotency_key: OperationKey,
) -> AssistanceWindowResponse:
    try:
        request = locked_request(session, request_id)
        _require_participant(session, request, user.id)
        previous = session.scalar(
            select(AssistanceWindow).where(
                AssistanceWindow.request_id == request_id,
                AssistanceWindow.proposer_id == user.id,
                AssistanceWindow.idempotency_key == idempotency_key,
            )
        )
        if previous is not None:
            if (previous.starts_at, previous.ends_at) != (data.starts_at, data.ends_at):
                raise HTTPException(409, "Idempotency key was used for different data.")
            response.status_code = 200
            return AssistanceWindowResponse.model_validate(previous)
        _require_active(request)
        if data.starts_at <= datetime.now(UTC):
            raise HTTPException(422, "Start time must be in the future.")
        current = session.scalar(
            select(AssistanceWindow).where(
                AssistanceWindow.request_id == request_id,
                AssistanceWindow.status.in_(("pending", "confirmed")),
            )
        )
        if current is not None:
            if current.status == "confirmed":
                raise HTTPException(409, "An assistance window is already confirmed.")
            current.status = "superseded"
            # Release the partial unique index slot before inserting its replacement.
            session.flush()

        row = AssistanceWindow(
            request_id=request_id,
            proposer_id=user.id,
            starts_at=data.starts_at,
            ends_at=data.ends_at,
            idempotency_key=idempotency_key,
        )
        session.add(row)
        session.flush()
        result = AssistanceWindowResponse.model_validate(row)
        session.commit()
        return result
    except SQLAlchemyError:
        raise _storage_failure(session) from None


def _respond_to_window(
    session: Session,
    request_id: UUID,
    window_id: UUID,
    user_id: UUID,
    status: Literal["confirmed", "declined"],
) -> AssistanceWindowResponse:
    try:
        request = locked_request(session, request_id)
        _require_participant(session, request, user_id)
        _require_active(request)
        row = session.scalar(
            select(AssistanceWindow).where(
                AssistanceWindow.id == window_id, AssistanceWindow.request_id == request_id
            )
        )
        if row is None:
            raise HTTPException(404, "Assistance window not found.")
        if row.proposer_id == user_id:
            raise HTTPException(403, "Only the other participant may respond to a proposal.")
        if row.status == status:
            return AssistanceWindowResponse.model_validate(row)
        if row.status != "pending":
            raise HTTPException(409, "Assistance window is no longer pending.")
        if status == "confirmed":
            if row.starts_at <= datetime.now(UTC):
                raise HTTPException(409, "Assistance window has already started.")
            row.confirmer_id = user_id
        row.status = status
        result = AssistanceWindowResponse.model_validate(row)
        session.commit()
        return result
    except SQLAlchemyError:
        raise _storage_failure(session) from None


@router.post("/{window_id}/confirm", response_model=AssistanceWindowResponse)
def confirm_assistance_window(
    request_id: UUID, window_id: UUID, user: CurrentUser, session: DatabaseSession
) -> AssistanceWindowResponse:
    return _respond_to_window(session, request_id, window_id, user.id, "confirmed")


@router.post("/{window_id}/decline", response_model=AssistanceWindowResponse)
def decline_assistance_window(
    request_id: UUID, window_id: UUID, user: CurrentUser, session: DatabaseSession
) -> AssistanceWindowResponse:
    return _respond_to_window(session, request_id, window_id, user.id, "declined")
