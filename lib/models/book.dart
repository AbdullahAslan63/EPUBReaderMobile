enum ConversionStatus { ready, converting, failed }

const _unset = Object();

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.filePath,
    this.coverImagePath,
    required this.addedAt,
    this.lastOpenedAt,
    this.lastCfi,
    this.progressPercent = 0,
    this.conversionStatus = ConversionStatus.ready,
    this.conversionJobId,
    this.localSourcePath,
    this.conversionError,
    this.clothIndex,
    this.textLength,
    this.contentHash,
    this.reviewPages = 0,
    this.fileMissing = false,
  });

  final String id;
  final String title;
  final String author;

  /// Bellekte mutlak yol; Hive'da belge klasörüne göreli saklanır
  /// (bkz. LibraryService).
  final String filePath;
  final String? coverImagePath;
  final DateTime addedAt;
  final DateTime? lastOpenedAt;
  final String? lastCfi;
  final double progressPercent;
  final ConversionStatus conversionStatus;
  final String? conversionJobId;
  final String? localSourcePath;
  final String? conversionError;

  /// Kapaktan eşlenen cilt bezi; yoksa kimlikten türetilir.
  final int? clothIndex;

  /// Metin dosyalarının bayt toplamı; sırt kalınlığını belirler.
  final int? textLength;

  /// Yinelenen kitabı fark etmek için EPUB içeriğinin SHA-256 özeti.
  final String? contentHash;

  /// Dönüşümde düşük güvenle okunan sayfa sayısı.
  final int reviewPages;

  /// Kalıcı değildir; kitaplık yüklenirken bir kez denetlenir.
  final bool fileMissing;

  bool get isConverting => conversionStatus == ConversionStatus.converting;

  bool get isFailed => conversionStatus == ConversionStatus.failed;

  bool get isReady =>
      conversionStatus == ConversionStatus.ready && filePath.isNotEmpty;

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? filePath,
    Object? coverImagePath = _unset,
    DateTime? addedAt,
    DateTime? lastOpenedAt,
    Object? lastCfi = _unset,
    double? progressPercent,
    ConversionStatus? conversionStatus,
    Object? conversionJobId = _unset,
    Object? localSourcePath = _unset,
    Object? conversionError = _unset,
    int? clothIndex,
    int? textLength,
    String? contentHash,
    int? reviewPages,
    bool? fileMissing,
  }) {
    return Book(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      filePath: filePath ?? this.filePath,
      coverImagePath: _pick(coverImagePath, this.coverImagePath),
      addedAt: addedAt ?? this.addedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      lastCfi: _pick(lastCfi, this.lastCfi),
      progressPercent: progressPercent ?? this.progressPercent,
      conversionStatus: conversionStatus ?? this.conversionStatus,
      conversionJobId: _pick(conversionJobId, this.conversionJobId),
      localSourcePath: _pick(localSourcePath, this.localSourcePath),
      conversionError: _pick(conversionError, this.conversionError),
      clothIndex: clothIndex ?? this.clothIndex,
      textLength: textLength ?? this.textLength,
      contentHash: contentHash ?? this.contentHash,
      reviewPages: reviewPages ?? this.reviewPages,
      fileMissing: fileMissing ?? this.fileMissing,
    );
  }

  static String? _pick(Object? next, String? current) =>
      identical(next, _unset) ? current : next as String?;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'author': author,
      'filePath': filePath,
      'coverImagePath': coverImagePath,
      'addedAt': addedAt.toIso8601String(),
      'lastOpenedAt': lastOpenedAt?.toIso8601String(),
      'lastCfi': lastCfi,
      'progressPercent': progressPercent,
      'conversionStatus': conversionStatus.name,
      'conversionJobId': conversionJobId,
      'localSourcePath': localSourcePath,
      'conversionError': conversionError,
      'clothIndex': clothIndex,
      'textLength': textLength,
      'contentHash': contentHash,
      'reviewPages': reviewPages,
    };
  }

  factory Book.fromMap(Map<dynamic, dynamic> map) {
    return Book(
      id: map['id'] as String,
      title: map['title'] as String,
      author: map['author'] as String,
      filePath: map['filePath'] as String,
      coverImagePath: map['coverImagePath'] as String?,
      addedAt: DateTime.parse(map['addedAt'] as String),
      lastOpenedAt: map['lastOpenedAt'] != null
          ? DateTime.parse(map['lastOpenedAt'] as String)
          : null,
      lastCfi: map['lastCfi'] as String?,
      progressPercent: (map['progressPercent'] as num?)?.toDouble() ?? 0,
      conversionStatus: _statusFromName(map['conversionStatus']),
      conversionJobId: map['conversionJobId'] as String?,
      localSourcePath: map['localSourcePath'] as String?,
      conversionError: map['conversionError'] as String?,
      clothIndex: (map['clothIndex'] as num?)?.toInt(),
      textLength: (map['textLength'] as num?)?.toInt(),
      contentHash: map['contentHash'] as String?,
      reviewPages: (map['reviewPages'] as num?)?.toInt() ?? 0,
    );
  }

  static ConversionStatus _statusFromName(Object? raw) {
    for (final status in ConversionStatus.values) {
      if (status.name == raw) return status;
    }
    return ConversionStatus.ready;
  }
}
