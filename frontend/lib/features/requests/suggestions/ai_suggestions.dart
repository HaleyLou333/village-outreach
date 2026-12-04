import '../services/request_service.dart';

class AiSuggestions {
  final String? category;
  final String? urgency;
  const AiSuggestions({this.category, this.urgency});

  bool get available => category != null || urgency != null;

  factory AiSuggestions.fromJson(Object? json) {
    if (json is! Map) return const AiSuggestions();
    const categories = {
      'FOOD_ASSISTANCE',
      'TRANSPORTATION',
      'CHILDCARE',
      'DONATED_ITEMS',
      'DELIVERY_HELP',
      'LOCAL_SERVICES',
    };
    final category = json['category'];
    final priority = json['priority_hint'];
    return AiSuggestions(
      category: category is String && categories.contains(category)
          ? category
          : null,
      urgency:
          priority is String &&
              const {
                'standard',
                'time_sensitive',
              }.contains(priority.toLowerCase())
          ? priority.toLowerCase()
          : null,
    );
  }
}

abstract class AiSuggestionRepository {
  Future<AiSuggestions> suggest(String text);
}

class ApiAiSuggestionRepository implements AiSuggestionRepository {
  final RequestService service;
  ApiAiSuggestionRepository(this.service);

  @override
  Future<AiSuggestions> suggest(String text) async {
    final input = text.trim();
    if (input.isEmpty || input.length > 4000 || input.contains('\u0000')) {
      return const AiSuggestions();
    }
    final result = await service
        .requestJson(
          'POST',
          '/ai/suggestions',
          operation: 'Load optional suggestions',
          body: {'text': input},
        )
        .timeout(const Duration(seconds: 12));
    return AiSuggestions.fromJson(result);
  }
}
