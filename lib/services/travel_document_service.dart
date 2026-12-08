import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/travel_document.dart';
import 'supabase_service.dart';

/// Service untuk mengambil daftar Dokumen Perjalanan dari Supabase
/// tabel `dokumen_perjalanan` (sama dengan halaman Web Dokumen-Dokumen).
class TravelDocumentService {
  static const String _tableName = 'dokumen_perjalanan';
  static const String _selectColumns =
      'id, title, sub_title, description, content, cover, attachment_url, pdf_url, pdf_name, category, visibility, is_published, created_by, created_at, updated_at, '
      'dokumen_recipient_rules(id, recipient_role, recipient_mode, dokumen_recipient_users(profile_id))';

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool _isValidUuid(String? value) {
    if (value == null) return false;
    return _uuidRegex.hasMatch(value.trim());
  }

  /// Mengambil identitas user yang sedang login (profile id & role) tanpa fallback kloter lain.
  static Future<({String? userId, String? userRole})> _getCurrentUserIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    String? userId = prefs.getString('user_id') ?? prefs.getString('id');
    String? userRole = prefs.getString('role');
    final email = prefs.getString('email')?.trim();

    if (!_isValidUuid(userId)) {
      final supaUser = SupabaseService.client?.auth.currentUser;
      if (supaUser != null && _isValidUuid(supaUser.id)) {
        userId = supaUser.id;
        await prefs.setString('id', userId);
        await prefs.setString('user_id', userId);
      } else {
        userId = null;
      }
    } else {
      userId = userId!.trim();
    }

    if (userRole != null && (userRole.trim().isEmpty || userRole.trim() == '-')) {
      userRole = null;
    }

    // Jika userId atau role belum lengkap, sinkronkan dari tabel profiles di Supabase
    if ((userId == null || userRole == null) &&
        ((userId != null) || (email != null && email.isNotEmpty))) {
      Map<String, dynamic>? profile;

      try {
        final client = SupabaseService.client;
        if (client != null) {
          if (userId != null) {
            profile = await client
                .from('profiles')
                .select('id, role')
                .eq('id', userId)
                .maybeSingle();
          } else if (email != null && email.isNotEmpty) {
            profile = await client
                .from('profiles')
                .select('id, role')
                .eq('email', email)
                .maybeSingle();
          }
        }
      } catch (e) {
        debugPrint('⚠️ [TravelDocumentService] Error lookup profile via client: $e');
      }

      if (profile == null) {
        try {
          final filter = userId != null
              ? 'id=eq.$userId'
              : 'email=eq.${Uri.encodeQueryComponent(email!)}';
          final uri = Uri.parse(
            '${SupabaseConfig.supabaseUrl}/rest/v1/profiles?select=id,role&$filter&limit=1',
          );
          final res = await http.get(uri, headers: SupabaseConfig.restHeaders);
          if (res.statusCode >= 200 && res.statusCode < 300) {
            final decoded = jsonDecode(res.body);
            if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
              profile = Map<String, dynamic>.from(decoded.first as Map);
            }
          }
        } catch (e) {
          debugPrint('⚠️ [TravelDocumentService] Error lookup profile via REST: $e');
        }
      }

      if (profile != null) {
        final foundId = profile['id']?.toString().trim();
        final foundRole = profile['role']?.toString().trim();
        if (userId == null && _isValidUuid(foundId)) {
          userId = foundId;
          await prefs.setString('id', userId!);
          await prefs.setString('user_id', userId);
        }
        if (userRole == null && foundRole != null && foundRole.isNotEmpty) {
          userRole = foundRole;
          await prefs.setString('role', userRole);
        }
      }
    }

    return (userId: userId, userRole: userRole?.trim());
  }

  static Future<List<TravelDocument>> getDocuments() async {
    Object? lastError;
    List<TravelDocument>? rawDocs;

    // 1. Coba lewat Supabase client
    try {
      final client = SupabaseService.client;
      if (client != null) {
        final res = await client
            .from(_tableName)
            .select(_selectColumns)
            .eq('is_published', true)
            .order('created_at', ascending: false);

        rawDocs = res
            .map(
              (m) => TravelDocument.fromMap(
                Map<String, dynamic>.from(m as Map),
              ),
            )
            .toList();
      }
    } catch (e) {
      lastError = e;
      debugPrint('⚠️ [TravelDocumentService] Error via client ($_tableName): $e');
    }

    // 2. Fallback lewat REST direct ke Supabase
    if (rawDocs == null) {
      try {
        final uri = Uri.parse(
          '${SupabaseConfig.supabaseUrl}/rest/v1/$_tableName'
          '?select=${Uri.encodeQueryComponent(_selectColumns)}&is_published=eq.true&order=created_at.desc',
        );
        final res = await http.get(uri, headers: SupabaseConfig.restHeaders);

        if (res.statusCode >= 200 && res.statusCode < 300) {
          final decoded = jsonDecode(res.body);
          if (decoded is List) {
            rawDocs = decoded
                .map(
                  (m) => TravelDocument.fromMap(
                    Map<String, dynamic>.from(m as Map),
                  ),
                )
                .toList();
          } else {
            rawDocs = [];
          }
        } else {
          throw Exception('Gagal mengambil dokumen (HTTP ${res.statusCode})');
        }
      } catch (e) {
        debugPrint('⚠️ [TravelDocumentService] Error via REST ($_tableName): $e');
        throw Exception(
          'Tidak dapat terhubung ke server dokumen. Pastikan koneksi internet aktif. (${lastError ?? e})',
        );
      }
    }

    final identity = await _getCurrentUserIdentity();
    return rawDocs
        .where(
          (doc) => doc.isVisibleTo(
            userId: identity.userId,
            userRole: identity.userRole,
          ),
        )
        .toList();
  }
}
