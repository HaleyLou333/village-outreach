"""AI suggestion service integration."""

from app.schemas.ai import SuggestionResponse


def get_ai_suggestions(text: str) -> SuggestionResponse:
    # Load AI adapters only when suggestions are requested.
    from ai.classification.adapter import ClassificationAdapter
    from ai.priority_hints.adapter import PriorityHintAdapter
    from ai.recommendations.adapter import RecommendationAdapter

    classification = ClassificationAdapter().classify(text)
    recommendation = RecommendationAdapter().recommend(text)
    priority = PriorityHintAdapter().suggest(text)

    return SuggestionResponse(
        category=classification.category,
        recommendation_type=recommendation.recommendation_type,
        priority_hint=priority.hint,
    )