import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/travel_document.dart';
import 'supabase_service.dart';

/// Service untuk mengambil daftar Dokumen Perjalanan dari Supabase
/// tabel `dokumen_perjalanan` (sama dengan halaman Web Dokumen-Dokumen).
class TravelDocumentService {
  static const String _tableName = 'dokumen_perjalanan';
  static const String _selectColumns =
      'id, title, sub_title, description, content, cover, attachment_url, pdf_url, pdf_name, category, visibility, is_published, created_at, updated_at';

  static Future<List<TravelDocument>> getDocuments() async {
    Object? lastError;

    // 1. Coba lewat Supabase client
    try {
      final client = SupabaseService.client;
      if (client != null) {
        final res = await client
            .from(_tableName)
            .select(_selectColumns)
            .order('created_at', ascending: false);

        return res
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
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.supabaseUrl}/rest/v1/$_tableName'
        '?select=$_selectColumns&order=created_at.desc',
      );
      final res = await http.get(uri, headers: SupabaseConfig.restHeaders);

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          return decoded
              .map(
                (m) => TravelDocument.fromMap(
                  Map<String, dynamic>.from(m as Map),
                ),
              )
              .toList();
        }
        return [];
      }

      throw Exception('Gagal mengambil dokumen (HTTP ${res.statusCode})');
    } catch (e) {
      debugPrint('⚠️ [TravelDocumentService] Error via REST ($_tableName): $e');
      throw Exception(
        'Tidak dapat terhubung ke server dokumen. Pastikan koneksi internet aktif. (${lastError ?? e})',
      );
    }
  }
}
