"""Timezone-aware proposal input and participant-only schedule responses."""

from datetime import UTC, datetime
from typing import Literal, Self
from uuid import UUID

from pydantic import AwareDatetime, BaseModel, ConfigDict, field_validator, model_validator


class AssistanceWindowCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    starts_at: AwareDatetime
    ends_at: AwareDatetime

    @field_validator("starts_at", "ends_at", mode="before")
    @classmethod
    def parse_timestamp(cls, value: object) -> datetime:
        if isinstance(value, datetime):
            return value
        if isinstance(value, str):
            return datetime.fromisoformat(value)
        raise ValueError("Timestamps must be ISO 8601 date-time strings.")

    @field_validator("starts_at", "ends_at")
    @classmethod
    def normalize_timestamp(cls, value: datetime) -> datetime:
        try:
            return value.astimezone(UTC)
        except OverflowError:
            raise ValueError("Timestamp is outside the supported UTC range.") from None

    @model_validator(mode="after")
    def require_ordered_range(self) -> Self:
        if self.ends_at <= self.starts_at:
            raise ValueError("End time must be after start time.")
        return self


class AssistanceWindowResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    request_id: UUID
    proposer_id: UUID
    confirmer_id: UUID | None
    replaces_window_id: UUID | None = None
    starts_at: AwareDatetime
    ends_at: AwareDatetime
    status: Literal["pending", "confirmed", "declined", "superseded"]
    created_at: AwareDatetime
