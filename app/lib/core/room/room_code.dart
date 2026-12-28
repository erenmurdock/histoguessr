/// Room codes (A13.5): 6 characters of the server's alphabet (A13.1), which
/// leaves out what is easily mixed up (I L O U 0 1).
library;

const int roomCodeLength = 6;

final RegExp _allowed = RegExp('[A-HJKMNP-TV-Z2-9]');
final RegExp _separators = RegExp(r'[\s\-_.–—]');
final RegExp _link = RegExp(r'/oda/([^/?#\s]+)', caseSensitive: false);

/// What a typed or pasted text means as a code.
typedef TypedRoomCode = ({String code, bool rejected});

/// Reads [raw]: capitals, no spaces or dashes, at most [roomCodeLength]
/// characters; a pasted invitation gives the code of its link. `rejected` =
/// something was left out that no code contains.
TypedRoomCode readRoomCode(String raw) {
  final text = (_link.firstMatch(raw)?.group(1) ?? raw)
      .replaceAll(_separators, '')
      .toUpperCase();
  final kept = StringBuffer();
  var rejected = false;
  for (final c in text.split('')) {
    if (_allowed.hasMatch(c)) {
      kept.write(c);
    } else {
      rejected = true;
    }
  }
  final code = kept.toString();
  return (
    code: code.length > roomCodeLength
        ? code.substring(0, roomCodeLength)
        : code,
    rejected: rejected,
  );
}

final RegExp _whole = RegExp('^[A-HJKMNP-TV-Z2-9]{6}\$');

/// The code in the form the server prints it, or null when [raw] cannot be
/// one (then nobody needs to ask the server).
String? parseRoomCode(String raw) {
  final code = raw.replaceAll(_separators, '').toUpperCase();
  return _whole.hasMatch(code) ? code : null;
}
