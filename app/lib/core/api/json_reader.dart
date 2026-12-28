/// A response did not match the documented RPC contract.
class ApiParseException implements Exception {
  const ApiParseException(this.path, this.expected);

  final String path;
  final String expected;

  @override
  String toString() => 'ApiParseException: $path: $expected bekleniyor';
}

/// Strict reader over one JSON object; [path] prefixes error locations.
class JsonReader {
  JsonReader(this._json, [this.path = '']);

  /// Wraps [value], which must be an object.
  factory JsonReader.root(Object? value, [String path = '']) {
    if (value is Map) return JsonReader(Map<String, dynamic>.from(value), path);
    throw ApiParseException(path.isEmpty ? '(kök)' : path, 'nesne');
  }

  final Map<String, dynamic> _json;
  final String path;

  String _p(String key) => path.isEmpty ? key : '$path.$key';

  Never _fail(String key, String expected) =>
      throw ApiParseException(_p(key), expected);

  String string(String key) {
    final v = _json[key];
    return v is String ? v : _fail(key, 'string');
  }

  String? optString(String key) {
    final v = _json[key];
    if (v == null) return null;
    return v is String ? v : _fail(key, 'string');
  }

  bool boolean(String key) {
    final v = _json[key];
    return v is bool ? v : _fail(key, 'bool');
  }

  int integer(String key) {
    final v = _json[key];
    if (v is int) return v;
    if (v is num && v == v.truncateToDouble()) return v.toInt();
    return _fail(key, 'tamsayı');
  }

  int? optInteger(String key) => _json[key] == null ? null : integer(key);

  double number(String key) {
    final v = _json[key];
    return v is num ? v.toDouble() : _fail(key, 'sayı');
  }

  double? optNumber(String key) => _json[key] == null ? null : number(key);

  DateTime dateTime(String key) {
    final v = _json[key];
    if (v is String) {
      final d = DateTime.tryParse(v);
      if (d != null) return d;
    }
    return _fail(key, 'zaman damgası');
  }

  DateTime? optDateTime(String key) =>
      _json[key] == null ? null : dateTime(key);

  JsonReader object(String key) {
    final v = _json[key];
    if (v is Map) return JsonReader(Map<String, dynamic>.from(v), _p(key));
    return _fail(key, 'nesne');
  }

  JsonReader? optObject(String key) => _json[key] == null ? null : object(key);

  List<JsonReader> objects(String key) {
    final v = _json[key];
    if (v is! List) return _fail(key, 'liste');
    return [
      for (var i = 0; i < v.length; i++)
        if (v[i] is Map)
          JsonReader(Map<String, dynamic>.from(v[i] as Map), '${_p(key)}[$i]')
        else
          _fail('$key[$i]', 'nesne'),
    ];
  }

  /// Like [objects], but a missing or null key is an empty list (fields added
  /// to a response later, e.g. A11.1 `hints`).
  List<JsonReader> optObjects(String key) =>
      _json[key] == null ? const [] : objects(key);

  /// List of whole numbers (room seats).
  List<int> integers(String key) {
    final v = _json[key];
    if (v is! List) return _fail(key, 'liste');
    return [
      for (var i = 0; i < v.length; i++)
        v[i] is num && v[i] == (v[i] as num).truncateToDouble()
            ? (v[i] as num).toInt()
            : _fail('$key[$i]', 'tamsayı'),
    ];
  }

  /// List of strings; null is an empty list.
  List<String> strings(String key) {
    final v = _json[key];
    if (v == null) return const [];
    if (v is! List) return _fail(key, 'liste');
    return [
      for (var i = 0; i < v.length; i++)
        v[i] is String ? v[i] as String : _fail('$key[$i]', 'string'),
    ];
  }
}
