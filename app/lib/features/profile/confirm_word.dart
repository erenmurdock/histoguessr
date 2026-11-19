/// Compares what the user typed with the confirmation word of their language
/// (A7.3, "SİL" / "DELETE"). Case and the Turkish dotted / dotless i do not
/// matter ("sil", "SIL", "SİL" all match); surrounding spaces are ignored.
bool confirmWordMatches(String typed, String word) =>
    _fold(typed.trim()).isNotEmpty && _fold(typed.trim()) == _fold(word.trim());

String _fold(String s) => s
    .replaceAll('İ', 'I')
    .replaceAll('ı', 'I')
    .replaceAll('i', 'I')
    .toUpperCase();
