/// Where paragraphs most likely go in text that came without them.
///
/// Open Library descriptions are often one block — a plot summary, then the
/// publisher's pitch, then praise, all run together — which reads as a
/// wall on a phone. [guess] splits a long block at sentence ends into
/// paragraphs of a few sentences each, with a break after an all-caps
/// opening tagline and before a sentence that turns to the pitch ("In this
/// thrilling debut…"). Text with any line break of its own — paragraphs, a
/// list, verse — is left exactly as it is.
class Paragraphs {
  Paragraphs._();

  /// A block longer than this is split; anything shorter reads fine whole.
  static const _long = 550;

  /// A paragraph ends at the first sentence end past this length.
  static const _target = 320;

  /// A last paragraph shorter than this joins the one before it rather than
  /// standing alone as a fragment.
  static const _shortest = 90;

  /// Words a period ends without ending the sentence: "Mr. Jones",
  /// "St. Petersburg", "No. 1".
  static const _abbreviations = {
    'mr', 'mrs', 'ms', 'dr', 'st', 'jr', 'sr', 'prof', 'mt', 'ft', 'vs',
    'no', 'vol', 'vols', 'etc', 'eg', 'ie', 'gen', 'col', 'capt', 'lt',
    'sgt', 'rev', 'fr', 'co', 'inc', 'ltd', 'ed', 'eds', 'ca', 'approx',
  };

  /// How a publisher's pitch or praise usually opens, after the story.
  static final _pitch = RegExp(
    r'^["“]?(?:In this\b|Full of\b|Now a\b|Perfect for\b|Fans of\b|'
    r'Praise for\b|This (?:edition|new edition)\b|Includes\b)',
  );

  /// Ends of sentences: closing punctuation, any closing quotes or
  /// brackets, space, then a capital or digit (perhaps after an opening
  /// quote) to start the next.
  static final _end = RegExp(
    r'[.!?…]+["”’)\]]*\s+(?=["“‘(\[]?[\p{Lu}\d])',
    unicode: true,
  );

  /// Only text that is one unbroken block is split. Any line break at all
  /// means whoever wrote it laid it out, and that layout stands — even a
  /// long paragraph among shorter ones.
  static String guess(String text) {
    final trimmed = text.trim();
    if (trimmed.contains('\n')) return trimmed;
    return _split(trimmed).where((p) => p.isNotEmpty).join('\n\n');
  }

  static List<String> _split(String text) {
    if (text.length <= _long) return [text];
    final sentences = sentencesOf(text);
    if (sentences.length < 3) return [text];

    final paragraphs = <String>[];
    var current = '';
    for (var i = 0; i < sentences.length; i++) {
      final sentence = sentences[i];
      final breakHere = current.isNotEmpty &&
          (current.length >= _target ||
              (i == 1 && _isTagline(sentences[0])) ||
              (current.length >= 120 && _pitch.hasMatch(sentence)));
      if (breakHere) {
        paragraphs.add(current);
        current = sentence;
      } else {
        current = current.isEmpty ? sentence : '$current $sentence';
      }
    }
    if (paragraphs.isNotEmpty && current.length < _shortest) {
      paragraphs.last = '${paragraphs.last} $current';
    } else {
      paragraphs.add(current);
    }
    return paragraphs;
  }

  /// [text] as sentences, keeping each one's punctuation. A period after an
  /// abbreviation, an initial ("George R. R. Martin") or a dotted short form
  /// ("U.S.") doesn't end one.
  static List<String> sentencesOf(String text) {
    final sentences = <String>[];
    var start = 0;
    for (final m in _end.allMatches(text)) {
      if (m.group(0)!.startsWith('.')) {
        final word = RegExp(r'[\p{L}.]+$', unicode: true)
                .firstMatch(text.substring(start, m.start))
                ?.group(0) ??
            '';
        final bare = word.replaceAll('.', '').toLowerCase();
        if (bare.length == 1 ||
            word.contains('.') ||
            _abbreviations.contains(bare)) {
          continue;
        }
      }
      sentences.add(text.substring(start, m.end).trim());
      start = m.end;
    }
    sentences.add(text.substring(start).trim());
    return sentences.where((s) => s.isNotEmpty).toList();
  }

  /// A shouted opening line: "ATTRACTION AT FIRST SIGHT CAN BE MESSY…"
  static bool _isTagline(String sentence) {
    final letters = RegExp(r'\p{L}', unicode: true).allMatches(sentence);
    if (letters.length < 8) return false;
    final upper = letters.where((l) => l.group(0) == l.group(0)!.toUpperCase());
    return upper.length / letters.length > 0.85;
  }
}
