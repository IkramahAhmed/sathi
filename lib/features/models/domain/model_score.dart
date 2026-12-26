/// How a new model did against the version before it.
enum Verdict { better, same, worse }

class ModelScore {
  const ModelScore({required this.name, required this.score});

  factory ModelScore.fromJson(Map<String, dynamic> json) =>
      ModelScore(name: json['name'] as String, score: (json['score'] as num).toDouble());

  final String name;
  final double score;
}

/// A new AI model and, when there is one, the version it replaces.
class ModelComparison {
  const ModelComparison({
    required this.model,
    required this.company,
    this.released,
    this.previous,
    this.verdict,
  });

  factory ModelComparison.fromJson(Map<String, dynamic> json) {
    final previous = json['previous'] as Map<String, dynamic>?;
    return ModelComparison(
      model: ModelScore.fromJson(json),
      company: json['company'] as String? ?? '',
      released: DateTime.tryParse(json['released'] as String? ?? ''),
      previous: previous == null ? null : ModelScore.fromJson(previous),
      verdict: Verdict.values.asNameMap()[json['verdict']],
    );
  }

  final ModelScore model;
  final String company;
  final DateTime? released;
  final ModelScore? previous;
  final Verdict? verdict;
}

/// Reads the `GET /v1/models` reply. Throws when it does not have the expected shape.
List<ModelComparison> modelsFromJson(Map<String, dynamic> json) => [
  for (final item in json['items'] as List<dynamic>) ModelComparison.fromJson(item as Map<String, dynamic>),
];
