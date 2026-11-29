"""Add private ratings and assistance windows.

Revision ID: 61fa37c49d2e
Revises: e671d6f9a2b0
"""

import sqlalchemy as sa
from alembic import op

revision = "61fa37c49d2e"
down_revision = "e671d6f9a2b0"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "request_ratings",
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("rater_id", sa.Uuid(), nullable=False),
        sa.Column("score", sa.SmallInteger(), nullable=False),
        sa.CheckConstraint("score BETWEEN 1 AND 5", name=op.f("ck_request_ratings_score_range")),
        sa.ForeignKeyConstraint(
            ["request_id"],
            ["app_private.help_requests.id"],
            name=op.f("fk_request_ratings_request_id_help_requests"),
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["rater_id"],
            ["app_private.users.id"],
            name=op.f("fk_request_ratings_rater_id_users"),
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("request_id", "rater_id", name=op.f("pk_request_ratings")),
        schema="app_private",
    )
    op.create_index(
        "ix_request_ratings_rater_id", "request_ratings", ["rater_id"], schema="app_private"
    )
    op.create_table(
        "assistance_windows",
        sa.Column("id", sa.Uuid(), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("proposer_id", sa.Uuid(), nullable=False),
        sa.Column("confirmer_id", sa.Uuid(), nullable=True),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("status", sa.Text(), server_default="pending", nullable=False),
        sa.Column("idempotency_key", sa.Text(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("clock_timestamp()"),
            nullable=False,
        ),
        sa.CheckConstraint("starts_at < ends_at", name=op.f("ck_assistance_windows_window_range")),
        sa.CheckConstraint(
            "status IN ('pending', 'confirmed', 'declined', 'superseded')",
            name=op.f("ck_assistance_windows_status_values"),
        ),
        sa.CheckConstraint(
            "(status = 'confirmed' AND confirmer_id IS NOT NULL AND confirmer_id <> proposer_id) "
            "OR (status <> 'confirmed' AND confirmer_id IS NULL)",
            name=op.f("ck_assistance_windows_confirmation_actor"),
        ),
        sa.ForeignKeyConstraint(
            ["request_id"],
            ["app_private.help_requests.id"],
            name=op.f("fk_assistance_windows_request_id_help_requests"),
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["proposer_id"],
            ["app_private.users.id"],
            name=op.f("fk_assistance_windows_proposer_id_users"),
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["confirmer_id"],
            ["app_private.users.id"],
            name=op.f("fk_assistance_windows_confirmer_id_users"),
            ondelete="RESTRICT",
        ),
        sa.CheckConstraint(
            "length(idempotency_key) BETWEEN 8 AND 128",
            name=op.f("ck_assistance_windows_idempotency_key_length"),
        ),
        sa.UniqueConstraint(
            "request_id",
            "proposer_id",
            "idempotency_key",
            name=op.f("uq_assistance_windows_request_proposer_key"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_assistance_windows")),
        schema="app_private",
    )
    op.create_index(
        "uq_assistance_windows_current_request",
        "assistance_windows",
        ["request_id"],
        unique=True,
        schema="app_private",
        postgresql_where=sa.text("status IN ('pending', 'confirmed')"),
    )
    op.create_index(
        "ix_assistance_windows_request_created",
        "assistance_windows",
        ["request_id", "created_at", "id"],
        schema="app_private",
    )
    op.create_index(
        "ix_assistance_windows_proposer_id",
        "assistance_windows",
        ["proposer_id"],
        schema="app_private",
    )
    op.create_index(
        "ix_assistance_windows_confirmer_id",
        "assistance_windows",
        ["confirmer_id"],
        schema="app_private",
    )
    op.execute(
        "REVOKE ALL ON TABLE app_private.request_ratings, app_private.assistance_windows "
        "FROM PUBLIC"
    )
    op.execute("""DO $$ BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
            REVOKE ALL ON TABLE app_private.request_ratings, app_private.assistance_windows
                FROM anon;
        END IF;
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
            REVOKE ALL ON TABLE app_private.request_ratings, app_private.assistance_windows
                FROM authenticated;
        END IF;
    END $$;""")


def downgrade() -> None:
    op.drop_table("assistance_windows", schema="app_private")
    op.drop_table("request_ratings", schema="app_private")
