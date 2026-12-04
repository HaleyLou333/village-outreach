class RequestRating {
  final int? submittedScore;
  final int? receivedScore;

  const RequestRating({this.submittedScore, this.receivedScore});

  factory RequestRating.fromJson(Map<String, dynamic> json) {
    int? score(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! int || value < 1 || value > 5) {
        throw const FormatException('Invalid rating score');
      }
      return value;
    }

    final submitted = score('submitted_score');
    return RequestRating(
      submittedScore: submitted,
      receivedScore: submitted == null ? null : score('received_score'),
    );
  }
}
