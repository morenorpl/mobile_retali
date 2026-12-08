class TravelDocument {
  final String id;
  final String title;
  final String? subTitle;
  final String? description;
  final String? content;
  final String? cover;
  final String? attachmentUrl;
  final String? pdfUrl;
  final String? pdfName;
  final String category;
  final String? visibility;
  final bool isPublished;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const TravelDocument({
    required this.id,
    required this.title,
    this.subTitle,
    this.description,
    this.content,
    this.cover,
    this.attachmentUrl,
    this.pdfUrl,
    this.pdfName,
    this.category = 'dokumen',
    this.visibility,
    this.isPublished = true,
    this.createdAt,
    this.updatedAt,
  });

  /// URL/Base64 gambar cover (mendukung kolom 'cover' atau fallback 'attachment_url')
  String? get displayCover {
    if (cover != null && cover!.trim().isNotEmpty) return cover!.trim();
    if (attachmentUrl != null && attachmentUrl!.trim().isNotEmpty) {
      return attachmentUrl!.trim();
    }
    return null;
  }

  bool get hasCover => displayCover != null && displayCover!.isNotEmpty;

  /// URL/Base64 file PDF terlampir
  String? get displayPdfUrl {
    if (pdfUrl != null && pdfUrl!.trim().isNotEmpty) return pdfUrl!.trim();
    return null;
  }

  bool get hasPdf => displayPdfUrl != null && displayPdfUrl!.isNotEmpty;

  /// Nama tampilan file PDF terlampir
  String get displayPdfName {
    if (pdfName != null && pdfName!.trim().isNotEmpty) return pdfName!.trim();
    return 'Lampiran Dokumen PDF';
  }

  factory TravelDocument.fromMap(Map<String, dynamic> map) {
    return TravelDocument(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Dokumen Tanpa Judul',
      subTitle: map['sub_title']?.toString(),
      description: map['description']?.toString(),
      content: map['content']?.toString(),
      cover: map['cover']?.toString(),
      attachmentUrl: map['attachment_url']?.toString(),
      pdfUrl: map['pdf_url']?.toString(),
      pdfName: map['pdf_name']?.toString(),
      category: map['category']?.toString() ?? 'dokumen',
      visibility: map['visibility']?.toString(),
      isPublished: map['is_published'] != false,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
    );
  }

  factory TravelDocument.fromJson(Map<String, dynamic> json) =>
      TravelDocument.fromMap(json);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'sub_title': subTitle,
      'description': description,
      'content': content,
      'cover': cover,
      'attachment_url': attachmentUrl,
      'pdf_url': pdfUrl,
      'pdf_name': pdfName,
      'category': category,
      'visibility': visibility,
      'is_published': isPublished,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }
}
