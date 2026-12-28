/// The parts of the path, in learning order.
enum TermGroup {
  basics,
  models,
  knowledge,
  agents,
  production,
  devBasics,
  devDelivery,
  devContainers,
  devCloud,
  devReliability,
}

/// One thing to learn, with its quiz question.
class Term {
  const Term(this.name, this.group, {required this.meaning, required this.example, required this.right, required this.wrong});

  /// Also the key of the saved progress, so a published name must not change.
  final String name;
  final TermGroup group;
  final String meaning;
  final String example;

  /// The right quiz option, and the two wrong ones.
  final String right;
  final (String, String) wrong;
}
