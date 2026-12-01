/// Searching a list of people by name, the way the admin web page does it
/// (`fold` in `app.js`): with no regard for capitals or for the marks on a letter,
/// so that "hoang" finds "Hồ Lê Minh Hoàng" as well as "Hoàng" does.
///
/// The server cannot do this for the app (the day list is read whole and searched
/// here), and the keyboard of a phone with no Vietnamese on it can only type the
/// plain letters.
///
/// The one fold of the app: the lists of the Lịch sử tab and the Nhân sự list
/// (`staff/staff_roster.dart`) both search with it, so a word finds the same people
/// on both tabs. The Nhân sự list had a copy of its own until slice S11.
library;

/// What a search compares: lower case, with the tone marks and the stroke of "đ"
/// taken off, so "Hồ Lê Minh Hoàng" is "ho le minh hoang".
///
/// Both ways of writing an accented letter are handled: the single character ("ế")
/// and the plain letter followed by combining marks ("e" and two marks), which is
/// what some keyboards and some databases produce.
String foldName(String text) {
  final out = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    // A combining mark of a letter written in pieces.
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    out.write(_unmarked[rune] ?? String.fromCharCode(rune));
  }
  return out.toString();
}

/// The Vietnamese letters, by the plain letter each one is read as. Lower case only:
/// [foldName] lowers the text first.
const Map<String, String> _marked = {
  'a': 'àáảãạăằắẳẵặâầấẩẫậ',
  'e': 'èéẻẽẹêềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọôồốổỗộơờớởỡợ',
  'u': 'ùúủũụưừứửữự',
  'y': 'ỳýỷỹỵ',
  'd': 'đ',
};

final Map<int, String> _unmarked = {
  for (final entry in _marked.entries)
    for (final rune in entry.value.runes) rune: entry.key,
};

/// The words of a search box, folded: "Minh  HOÀNG" is `[minh, hoang]`. A person
/// matches when every word is found in them, in any order.
List<String> searchWords(String query) => foldName(
  query,
).split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();

/// Whether somebody called [name], with the employee [code], is found by [words].
/// No words finds everybody.
bool matchesWords(List<String> words, String name, String code) {
  if (words.isEmpty) return true;
  final haystack = '${foldName(name)} ${foldName(code)}';
  return words.every(haystack.contains);
}
