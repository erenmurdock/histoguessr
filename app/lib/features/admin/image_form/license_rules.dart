/// The licence whitelist of the server (A8.4): a pure copy of
/// `private.license_allowed` (migration `20261124100000_a8_3_image_authoring`)
/// so the form and the bulk import can say "not allowed" before sending.
/// Help only; the server decides.
///
/// Server rule, with `v = regexp_replace(replace(lower(btrim(x)), '_', ' '),
/// '\s+', ' ', 'g')`:
/// - allowed: `v` in (`public domain`, `cc0`, `cc0 1.0`), or
/// - `v` has no `\m(nc|nd)\M` word and no `-nc` / `-nd`, and matches
///   `^cc by(-sa)? [0-9]\.[0-9]$`.
bool licenseAllowed(String? license) {
  if (license == null) return false;
  // btrim() trims spaces only; the whitespace runs are folded afterwards.
  final v = license
      .replaceAll(RegExp(r'^ +| +$'), '')
      .toLowerCase()
      .replaceAll('_', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (v == 'public domain' || v == 'cc0' || v == 'cc0 1.0') return true;
  // `\m` and `\M` are word starts / ends in Postgres; Dart has no direct
  // equivalent, `\b` around the word is the same for these ASCII tokens.
  final banned = RegExp(r'\b(nc|nd)\b|-nc|-nd');
  return !banned.hasMatch(v) &&
      RegExp(r'^cc by(-sa)? [0-9]\.[0-9]$').hasMatch(v);
}
