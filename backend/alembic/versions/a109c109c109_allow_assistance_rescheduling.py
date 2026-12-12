"""Allow a pending replacement alongside a confirmed assistance window."""

import sqlalchemy as sa
from alembic import op

revision = "a109c109c109"
down_revision = "61fa37c49d2e"
branch_labels = None
depends_on = None

SCHEMA = "app_private"
TABLE = "assistance_windows"
CONFIRMATION_CHECK = "ck_assistance_windows_confirmation_actor"


def upgrade() -> None:
    op.add_column(TABLE, sa.Column("replaces_window_id", sa.Uuid()), schema=SCHEMA)
    op.create_foreign_key(
        op.f("fk_assistance_windows_replaces_window_id_assistance_windows"),
        TABLE,
        TABLE,
        ["replaces_window_id"],
        ["id"],
        source_schema=SCHEMA,
        referent_schema=SCHEMA,
        ondelete="RESTRICT",
    )
    op.create_index(
        "ix_assistance_windows_replaces_window_id", TABLE, ["replaces_window_id"], schema=SCHEMA
    )
    op.drop_index("uq_assistance_windows_current_request", table_name=TABLE, schema=SCHEMA)
    for status in ("pending", "confirmed"):
        op.create_index(
            f"uq_assistance_windows_{status}_request",
            TABLE,
            ["request_id"],
            unique=True,
            schema=SCHEMA,
            postgresql_where=sa.text(f"status = '{status}'"),
        )
    op.drop_constraint(op.f(CONFIRMATION_CHECK), TABLE, type_="check", schema=SCHEMA)
    op.create_check_constraint(
        op.f(CONFIRMATION_CHECK),
        TABLE,
        "(confirmer_id IS NULL AND status <> 'confirmed') OR "
        "(confirmer_id IS NOT NULL AND confirmer_id <> proposer_id "
        "AND status IN ('confirmed', 'superseded'))",
        schema=SCHEMA,
    )


def downgrade() -> None:
    # Keep the active confirmed appointment when restoring the single active slot.
    op.execute(
        "UPDATE app_private.assistance_windows SET status = 'superseded' "
        "WHERE status = 'pending' AND replaces_window_id IS NOT NULL"
    )
    op.execute(
        "UPDATE app_private.assistance_windows SET confirmer_id = NULL "
        "WHERE status = 'superseded' AND confirmer_id IS NOT NULL"
    )
    op.create_index(
        "uq_assistance_windows_current_request",
        TABLE,
        ["request_id"],
        unique=True,
        schema=SCHEMA,
        postgresql_where=sa.text("status IN ('pending', 'confirmed')"),
    )
    for status in ("pending", "confirmed"):
        op.drop_index(f"uq_assistance_windows_{status}_request", table_name=TABLE, schema=SCHEMA)
    op.drop_constraint(op.f(CONFIRMATION_CHECK), TABLE, type_="check", schema=SCHEMA)
    op.create_check_constraint(
        op.f(CONFIRMATION_CHECK),
        TABLE,
        "(status = 'confirmed' AND confirmer_id IS NOT NULL AND confirmer_id <> proposer_id) "
        "OR (status <> 'confirmed' AND confirmer_id IS NULL)",
        schema=SCHEMA,
    )
    op.drop_index("ix_assistance_windows_replaces_window_id", table_name=TABLE, schema=SCHEMA)
    op.drop_column(TABLE, "replaces_window_id", schema=SCHEMA)
