"""Enqueue private inbox reminders from a one-shot scheduled job."""

import sys
from datetime import UTC, datetime, timedelta
from uuid import UUID

from sqlalchemy import select, text
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session
from sqlalchemy.sql import SQLColumnExpression

from app.database.session import get_engine
from app.models import HelpRequest, Notification, Offer, User
from app.models.notification import RATING_REMINDER_FILTER
from app.models.rating import RequestRating

REMINDER_DELAY = timedelta(hours=24)
REQUEST_BATCH_SIZE = 100
REMINDER_TYPE = "rating_reminder"


def _eligible_recipients(request_id: UUID | SQLColumnExpression[UUID]):
    submitted = (
        select(RequestRating.request_id)
        .where(RequestRating.request_id == request_id, RequestRating.rater_id == User.id)
        .correlate(HelpRequest, User)
        .exists()
    )
    reminded = (
        select(Notification.id)
        .where(
            Notification.request_id == request_id,
            Notification.recipient_id == User.id,
            Notification.type == REMINDER_TYPE,
        )
        .correlate(HelpRequest, User)
        .exists()
    )
    return select(User.id).where(
        User.status == "active", User.notifications_enabled.is_(True), ~submitted, ~reminded
    )


def send_rating_reminders(session: Session, *, now: datetime) -> int:
    """Send one bounded batch and return the number of new inbox events."""
    missing_recipient = (
        _eligible_recipients(HelpRequest.id)
        .where(User.id.in_((HelpRequest.requester_id, Offer.helper_id)))
        .correlate(HelpRequest, Offer)
        .exists()
    )
    requests = session.execute(
        select(HelpRequest.id, HelpRequest.requester_id, Offer.helper_id)
        .join(Offer, Offer.request_id == HelpRequest.id)
        .where(
            HelpRequest.status == "completed",
            HelpRequest.updated_at <= now - REMINDER_DELAY,
            Offer.status == "accepted",
            missing_recipient,
        )
        .order_by(HelpRequest.updated_at, HelpRequest.id)
        .limit(REQUEST_BATCH_SIZE)
        .with_for_update(of=HelpRequest, skip_locked=True)
    ).all()

    # Rating submission takes the same request lock. Recheck in a new statement
    # under that lock and hold a shared recipient lock until the preference decision commits.
    queued = 0
    for request_id, requester_id, helper_id in requests:
        recipients = session.scalars(
            _eligible_recipients(request_id)
            .where(User.id.in_((requester_id, helper_id)))
            .with_for_update(read=True, of=User)
        ).all()
        for recipient_id in recipients:
            notification_id = session.scalar(
                insert(Notification)
                .values(
                    request_id=request_id,
                    recipient_id=recipient_id,
                    type=REMINDER_TYPE,
                )
                .on_conflict_do_nothing(
                    index_elements=[Notification.recipient_id, Notification.request_id],
                    index_where=text(RATING_REMINDER_FILTER),
                )
                .returning(Notification.id)
            )
            queued += notification_id is not None
    session.commit()
    return queued


def main() -> int:
    try:
        with Session(get_engine()) as session:
            count = send_rating_reminders(session, now=datetime.now(UTC))
    except (SQLAlchemyError, ValueError):
        print(
            "Rating reminder job could not finish. Check database access and migrations.",
            file=sys.stderr,
        )
        return 1
    print(f"Rating reminders queued: {count}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
