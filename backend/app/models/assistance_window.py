"""Private assistance proposals and their scheduling history."""

from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, ForeignKey, Index, Text, UniqueConstraint, Uuid, func, text
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base
from app.database.types import UTCDateTime


class AssistanceWindow(Base):
    __tablename__ = "assistance_windows"
    __table_args__ = (
        CheckConstraint("starts_at < ends_at", name="window_range"),
        CheckConstraint(
            "status IN ('pending', 'confirmed', 'declined', 'superseded')", name="status_values"
        ),
        CheckConstraint(
            "(confirmer_id IS NULL AND status <> 'confirmed') OR "
            "(confirmer_id IS NOT NULL AND confirmer_id <> proposer_id "
            "AND status IN ('confirmed', 'superseded'))",
            name="confirmation_actor",
        ),
        CheckConstraint("length(idempotency_key) BETWEEN 8 AND 128", name="idempotency_key_length"),
        UniqueConstraint(
            "request_id",
            "proposer_id",
            "idempotency_key",
            name="uq_assistance_windows_request_proposer_key",
        ),
        Index(
            "uq_assistance_windows_pending_request",
            "request_id",
            unique=True,
            postgresql_where=text("status = 'pending'"),
        ),
        Index(
            "uq_assistance_windows_confirmed_request",
            "request_id",
            unique=True,
            postgresql_where=text("status = 'confirmed'"),
        ),
        Index("ix_assistance_windows_request_created", "request_id", "created_at", "id"),
        Index("ix_assistance_windows_proposer_id", "proposer_id"),
        Index("ix_assistance_windows_confirmer_id", "confirmer_id"),
        Index("ix_assistance_windows_replaces_window_id", "replaces_window_id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid, primary_key=True, default=uuid4, server_default=text("gen_random_uuid()")
    )
    request_id: Mapped[UUID] = mapped_column(
        Uuid, ForeignKey("app_private.help_requests.id", ondelete="RESTRICT")
    )
    proposer_id: Mapped[UUID] = mapped_column(
        Uuid, ForeignKey("app_private.users.id", ondelete="RESTRICT")
    )
    confirmer_id: Mapped[UUID | None] = mapped_column(
        Uuid, ForeignKey("app_private.users.id", ondelete="RESTRICT")
    )
    replaces_window_id: Mapped[UUID | None] = mapped_column(
        Uuid, ForeignKey("app_private.assistance_windows.id", ondelete="RESTRICT")
    )
    starts_at: Mapped[datetime] = mapped_column(UTCDateTime())
    ends_at: Mapped[datetime] = mapped_column(UTCDateTime())
    status: Mapped[str] = mapped_column(Text, server_default="pending")
    idempotency_key: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(
        UTCDateTime(), server_default=func.clock_timestamp()
    )
