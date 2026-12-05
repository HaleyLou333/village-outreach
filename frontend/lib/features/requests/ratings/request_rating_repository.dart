import '../services/request_service.dart';
import 'request_rating.dart';

abstract class RequestRatingRepository {
  Future<RequestRating> load(String requestId);
  Future<RequestRating> submit(String requestId, int score);
}

class ApiRequestRatingRepository implements RequestRatingRepository {
  final RequestService service;
  const ApiRequestRatingRepository(this.service);

  String _path(String id) => '/requests/${Uri.encodeComponent(id)}/ratings';

  @override
  Future<RequestRating> load(String requestId) async => RequestRating.fromJson(
    await service.requestJson('GET', _path(requestId), operation: 'Load rating')
        as Map<String, dynamic>,
  );

  @override
  Future<RequestRating> submit(String requestId, int score) async {
    if (score < 1 || score > 5) {
      throw ArgumentError.value(score, 'score');
    }
    return RequestRating.fromJson(
      await service.requestJson(
        'POST',
        _path(requestId),
        operation: 'Submit rating',
        body: {'score': score},
      ) as Map<String, dynamic>,
    );
  }
}
