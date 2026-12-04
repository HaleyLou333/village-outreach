"""Add private rescheduling and rating reminder notifications.

Revision ID: a111c111c111
Revises: a109c109c109
"""

import sqlalchemy as sa
from alembic import op

revision = "a111c111c111"
down_revision = "a109c109c109"
branch_labels = None
depends_on = None

SCHEMA = "app_private"
PREVIOUS_TYPES = "'offer_received', 'offer_accepted', 'message_received'"
COORDINATION_TYPES = "'assistance_reschedule_proposed', 'rating_reminder'"


def _replace_notification_types(types: str) -> None:
    name = op.f("ck_notifications_type_values")
    op.drop_constraint(name, "notifications", schema=SCHEMA, type_="check")
    op.create_check_constraint(name, "notifications", f"type IN ({types})", schema=SCHEMA)


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column("notifications_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        schema=SCHEMA,
    )
    _replace_notification_types(f"{PREVIOUS_TYPES}, {COORDINATION_TYPES}")
    op.create_index(
        "uq_notifications_rating_reminder_recipient_request",
        "notifications",
        ["recipient_id", "request_id"],
        schema=SCHEMA,
        unique=True,
        postgresql_where=sa.text("type = 'rating_reminder'"),
    )
    op.create_index(
        "ix_help_requests_completed_updated",
        "help_requests",
        ["updated_at", "id"],
        schema=SCHEMA,
        postgresql_where=sa.text("status = 'completed'"),
    )


def downgrade() -> None:
    op.drop_index("ix_help_requests_completed_updated", table_name="help_requests", schema=SCHEMA)
    op.drop_index(
        "uq_notifications_rating_reminder_recipient_request",
        table_name="notifications",
        schema=SCHEMA,
    )
    op.execute(f"DELETE FROM app_private.notifications WHERE type IN ({COORDINATION_TYPES})")
    _replace_notification_types(PREVIOUS_TYPES)
    op.drop_column("users", "notifications_enabled", schema=SCHEMA)
