"""Persist the supported locale on private user profiles.

Revision ID: a081c081c081
Revises: a111c111c111
"""

import sqlalchemy as sa
from alembic import op

revision = "a081c081c081"
down_revision = "a111c111c111"
branch_labels = None
depends_on = None

SCHEMA = "app_private"


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column("locale", sa.Text(), nullable=False, server_default="en-US"),
        schema=SCHEMA,
    )
    op.create_check_constraint(
        op.f("ck_users_locale_values"),
        "users",
        "locale IN ('en-US', 'es-US')",
        schema=SCHEMA,
    )


def downgrade() -> None:
    op.drop_constraint(op.f("ck_users_locale_values"), "users", type_="check", schema=SCHEMA)
    op.drop_column("users", "locale", schema=SCHEMA)
