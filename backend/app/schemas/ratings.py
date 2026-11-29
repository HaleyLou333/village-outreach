"""Score input and the caller's view of both ratings."""

from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field

Score = Annotated[int, Field(strict=True, ge=1, le=5)]


class RatingCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    score: Score


class RatingResponse(BaseModel):
    submitted_score: Score | None
    received_score: Score | None
