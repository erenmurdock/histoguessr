/// Nickname format rules (A11.0a) as a client-side HELP only: the server
/// (`private.nickname_problem`, `public.set_profile`) has the final word and
/// also checks the block list and uniqueness, which the client never sees.
///
/// Mirror of the server: spaces trimmed, runs of spaces collapsed; 3-20
/// characters; only A-Z a-z 0-9, Turkish letters, â î û (and capitals),
/// space _ . -; at least one letter.
library;

enum NicknameProblem { tooShort, tooLong, badCharacter, noLetter }

const int nicknameMinLength = 3;
const int nicknameMaxLength = 20;

const String _letters = 'A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû';
final RegExp _allowed = RegExp('^[${_letters}0-9 _.-]+\$');
final RegExp _letter = RegExp('[$_letters]');
final RegExp _spaces = RegExp(' {2,}');

/// The display form the server stores.
String cleanNickname(String raw) {
  var s = raw;
  while (s.startsWith(' ')) {
    s = s.substring(1);
  }
  while (s.endsWith(' ')) {
    s = s.substring(0, s.length - 1);
  }
  return s.replaceAll(_spaces, ' ');
}

/// Null when [raw] passes the format rules.
NicknameProblem? nicknameProblem(String raw) {
  final s = cleanNickname(raw);
  final length = s.runes.length;
  if (length < nicknameMinLength) return NicknameProblem.tooShort;
  if (length > nicknameMaxLength) return NicknameProblem.tooLong;
  if (!_allowed.hasMatch(s)) return NicknameProblem.badCharacter;
  if (!_letter.hasMatch(s)) return NicknameProblem.noLetter;
  return null;
}
