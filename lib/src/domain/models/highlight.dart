/// A highlighted passage (optionally with a note) in an EPUB.
class Highlight {
  const Highlight({
    required this.cfi,
    required this.text,
    required this.note,
    required this.createdAt,
  });

  /// EPUB CFI range of the highlighted text (as produced by epub.js); unique per book.
  final String cfi;
  final String text;
  final String note;
  final DateTime createdAt;

  Highlight copyWith({String? note}) => Highlight(cfi: cfi, text: text, note: note ?? this.note, createdAt: createdAt);
}
