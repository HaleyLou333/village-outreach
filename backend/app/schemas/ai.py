from pydantic import BaseModel, ConfigDict, Field


class SuggestionRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    text: str = Field(min_length=1, max_length=4000)


class SuggestionResponse(BaseModel):
    category: str
    recommendation_type: str
    priority_hint: str