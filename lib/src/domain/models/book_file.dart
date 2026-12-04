enum BookFormat { epub, pdf }

class BookFile {
  const BookFile({
    required this.path,
    required this.title,
    required this.format,
    required this.modifiedAt,
    this.author,
    this.coverPath,
    this.metadataLoaded = false,
  });

  final String path;

  /// File name without extension until metadata is loaded, then the book's own title.
  final String title;
  final BookFormat format;
  final DateTime modifiedAt;
  final String? author;

  /// Cached cover image on disk, if one could be extracted/rendered.
  final String? coverPath;
  final bool metadataLoaded;

  BookFile withMetadata({String? title, String? author, String? coverPath}) => BookFile(
        path: path,
        title: (title == null || title.trim().isEmpty) ? this.title : title.trim(),
        format: format,
        modifiedAt: modifiedAt,
        author: author ?? this.author,
        coverPath: coverPath ?? this.coverPath,
        metadataLoaded: true,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'title': title,
        'format': format.name,
        'modifiedAt': modifiedAt.toIso8601String(),
        if (author != null) 'author': author,
        if (coverPath != null) 'coverPath': coverPath,
        'metadataLoaded': metadataLoaded,
      };

  factory BookFile.fromJson(Map<String, dynamic> json) => BookFile(
        path: json['path'] as String,
        title: json['title'] as String,
        format: BookFormat.values.firstWhere(
          (e) => e.name == json['format'],
          orElse: () => BookFormat.epub,
        ),
        modifiedAt: DateTime.parse(json['modifiedAt'] as String),
        author: json['author'] as String?,
        coverPath: json['coverPath'] as String?,
        metadataLoaded: json['metadataLoaded'] as bool? ?? false,
      );
}
