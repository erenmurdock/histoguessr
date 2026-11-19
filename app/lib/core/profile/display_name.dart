/// Display-name rules (A7.3). The database enforces the same: trimmed, 2-30
/// characters, no control characters (`profiles_display_name_check` and
/// `profiles_display_name_no_control`); this only gives early feedback.
enum DisplayNameProblem { tooShort, tooLong, controlCharacter }

final RegExp _control = RegExp(r'[\u0000-\u001F\u007F-\u009F  ]');

class DisplayNameResult {
  const DisplayNameResult.ok(String this.name) : problem = null;
  const DisplayNameResult.bad(DisplayNameProblem this.problem) : name = null;

  /// The trimmed name to send, when valid.
  final String? name;
  final DisplayNameProblem? problem;

  bool get isValid => problem == null;
}

DisplayNameResult validateDisplayName(String raw) {
  if (_control.hasMatch(raw.trim())) {
    return const DisplayNameResult.bad(DisplayNameProblem.controlCharacter);
  }
  final name = raw.trim();
  final length = name.runes.length;
  if (length < 2) {
    return const DisplayNameResult.bad(DisplayNameProblem.tooShort);
  }
  if (length > 30) {
    return const DisplayNameResult.bad(DisplayNameProblem.tooLong);
  }
  return DisplayNameResult.ok(name);
}
