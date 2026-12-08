class DokumenRecipientRule {
  final String id;
  final String recipientRole;
  final String recipientMode;
  final List<String> userIds;

  const DokumenRecipientRule({
    required this.id,
    required this.recipientRole,
    required this.recipientMode,
    this.userIds = const [],
  });

  factory DokumenRecipientRule.fromMap(Map<String, dynamic> map) {
    final rawUsers = map['dokumen_recipient_users'];
    final userIds = <String>[];
    if (rawUsers is List) {
      for (final u in rawUsers) {
        if (u is Map) {
          final pid = u['profile_id']?.toString().trim();
          if (pid != null && pid.isNotEmpty) {
            userIds.add(pid);
          }
        }
      }
    }
    return DokumenRecipientRule(
      id: map['id']?.toString() ?? '',
      recipientRole:
          (map['recipient_role']?.toString() ?? '').trim().toLowerCase(),
      recipientMode:
          (map['recipient_mode']?.toString() ?? 'all').trim().toLowerCase(),
      userIds: userIds,
    );
  }
}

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
  final List<DokumenRecipientRule> recipientRules;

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
    this.recipientRules = const [],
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

  /// Menentukan apakah dokumen ini boleh dilihat oleh user dengan [userId] dan [userRole].
  bool isVisibleTo({String? userId, String? userRole}) {
    if (!isPublished) return false;

    // Jika belum ada rule penerima sama sekali, fallback ke kolom visibility
    if (recipientRules.isEmpty) {
      final vis = (visibility ?? 'public').trim().toLowerCase();
      if (vis == 'public') return true;
      if (vis == 'all_tour_leaders') {
        return userRole?.trim().toLowerCase() == 'tour_leader';
      }
      return false;
    }

    final normalizedUserId = userId?.trim();
    final normalizedRole = userRole?.trim().toLowerCase();

    if (normalizedRole != null && normalizedRole.isNotEmpty) {
      final matchingRules = recipientRules
          .where((r) => r.recipientRole == normalizedRole)
          .toList();

      if (matchingRules.isEmpty) return false;

      for (final rule in matchingRules) {
        if (rule.recipientMode == 'all') return true;
        if (rule.recipientMode == 'selected' &&
            normalizedUserId != null &&
            normalizedUserId.isNotEmpty &&
            rule.userIds.contains(normalizedUserId)) {
          return true;
        }
      }
      return false;
    }

    // Fallback jika role user tidak diketahui
    for (final rule in recipientRules) {
      if (rule.recipientMode == 'all') return true;
      if (rule.recipientMode == 'selected' &&
          normalizedUserId != null &&
          normalizedUserId.isNotEmpty &&
          rule.userIds.contains(normalizedUserId)) {
        return true;
      }
    }
    return false;
  }

  factory TravelDocument.fromMap(Map<String, dynamic> map) {
    final rawRules = map['dokumen_recipient_rules'];
    final rules = <DokumenRecipientRule>[];
    if (rawRules is List) {
      for (final r in rawRules) {
        if (r is Map) {
          rules.add(
            DokumenRecipientRule.fromMap(Map<String, dynamic>.from(r)),
          );
        }
      }
    }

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
      recipientRules: rules,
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
