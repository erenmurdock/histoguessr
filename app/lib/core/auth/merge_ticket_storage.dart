import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Lifetime of a ticket on the server; the client forgets it at the same time.
const Duration mergeTicketLifetime = Duration(minutes: 30);

/// A guest-to-account transfer ticket (A7.2). The token is a secret: it is
/// never printed, logged, shown or put in a URL.
class MergeTicket {
  const MergeTicket({required this.token, required this.createdAt});

  final String token;
  final DateTime createdAt;

  bool isFresh(DateTime now) => now.difference(createdAt) < mergeTicketLifetime;

  @override
  String toString() => 'MergeTicket(***)';
}

/// Keeps the ticket across the redirect to Google / the mail link. Lives only
/// in this browser's storage. Reads and writes never throw.
class MergeTicketStorage {
  const MergeTicketStorage();

  static const String key = 'histoguessr.merge_ticket.v1';

  /// Replaces any older ticket.
  Future<void> save(MergeTicket ticket) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode({
          'token': ticket.token,
          'createdAt': ticket.createdAt.toUtc().millisecondsSinceEpoch,
        }),
      );
    } on Object {
      // Storage unavailable: no transfer, sign-in still works.
    }
  }

  /// Reads the ticket and removes it (single use). Null when there is none,
  /// it is unreadable, or it is older than [mergeTicketLifetime].
  Future<MergeTicket?> take(DateTime now) async {
    MergeTicket? ticket;
    String? raw;
    try {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(key);
      // Removed first: a broken record must not stay behind either.
      await prefs.remove(key);
    } on Object {
      return null;
    }
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is Map) {
        final token = json['token'];
        final at = json['createdAt'];
        if (token is String &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(token) &&
            at is int) {
          final t = MergeTicket(
            token: token,
            createdAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
          );
          if (t.isFresh(now.toUtc())) ticket = t;
        }
      }
    } on Object {
      // Broken record: none.
    }
    return ticket;
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } on Object {
      // Nothing to do.
    }
  }
}
