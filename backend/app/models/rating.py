"""Private scores submitted by participants of completed requests."""

from uuid import UUID

from sqlalchemy import CheckConstraint, ForeignKey, SmallInteger, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base


class RequestRating(Base):
    __tablename__ = "request_ratings"
    __table_args__ = (CheckConstraint("score BETWEEN 1 AND 5", name="score_range"),)

    request_id: Mapped[UUID] = mapped_column(
        Uuid, ForeignKey("app_private.help_requests.id", ondelete="RESTRICT"), primary_key=True
    )
    rater_id: Mapped[UUID] = mapped_column(
        Uuid,
        ForeignKey("app_private.users.id", ondelete="RESTRICT"),
        primary_key=True,
        index=True,
    )
    score: Mapped[int] = mapped_column(SmallInteger)
