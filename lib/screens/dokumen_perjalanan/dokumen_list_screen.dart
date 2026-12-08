import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../helpers/file_saver.dart';
import '../../models/travel_document.dart';
import '../../services/travel_document_service.dart';

class DokumenListScreen extends StatefulWidget {
  const DokumenListScreen({super.key});

  @override
  State<DokumenListScreen> createState() => _DokumenListScreenState();
}

class _DokumenListScreenState extends State<DokumenListScreen> {
  // Retali-Sistem Design Palette (Navy & Gold — seragam dengan Persiapan Diniyah)
  static const Color primaryDark = Color(0xFF0D1523);
  static const Color primaryNavy = Color(0xFF1B3167);
  static const Color secondaryNavy = Color(0xFF263754);
  static const Color accentGold = Color(0xFFEAB308);
  static const Color surface = Colors.white;
  static const Color background = Color(0xFFF8FAFC);
  static const Color cardBg = Colors.white;
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color borderColor = Color(0xFFE2E8F0);
  static const Color successColor = Color(0xFF10B981);
  static const Color errorColor = Color(0xFFEF4444);
  static const Color warningColor = Color(0xFFF59E0B);
  static const Color roseBg = Color(0xFFFFF1F2);
  static const Color roseBorder = Color(0xFFFECDD3);
  static const Color roseText = Color(0xFFBE123C);

  late Future<List<TravelDocument>> _future;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    setState(() {
      _future = TravelDocumentService.getDocuments();
    });
  }

  Future<void> _refresh() async {
    _loadData();
    await _future;
  }

  static String _stripHtml(String? text) {
    if (text == null) return '';
    return text
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div|h[1-6]|blockquote)>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
        .replaceAll(RegExp(r'</li>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Membangun widget gambar cover (mendukung base64, assets, dan network URL)
  Widget _buildCoverImage(
    String url, {
    BoxFit fit = BoxFit.contain,
    double? width,
    double? height,
  }) {
    final bool isCompact = height != null && height < 110;

    if (url.startsWith('data:image/')) {
      try {
        final commaIdx = url.indexOf(',');
        if (commaIdx != -1) {
          final base64Str = url.substring(commaIdx + 1).trim();
          final bytes = base64Decode(base64Str);
          return Image.memory(
            bytes,
            fit: fit,
            width: width ?? double.infinity,
            height: height,
          );
        }
      } catch (e) {
        debugPrint("Error decoding base64 image: $e");
      }
      return Container(
        height: height ?? 140,
        width: width ?? double.infinity,
        color: const Color(0xFFF1F5F9),
        alignment: Alignment.center,
        child: isCompact
            ? const Icon(Icons.broken_image_outlined, color: textMuted, size: 28)
            : const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.broken_image_outlined, color: textMuted, size: 36),
                  SizedBox(height: 6),
                  Text(
                    "Format gambar tidak valid",
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ],
              ),
      );
    }

    if (url.startsWith('assets/')) {
      return Image.asset(
        url,
        fit: fit,
        width: width ?? double.infinity,
        height: height,
        errorBuilder: (context, error, stackTrace) => Container(
          height: height ?? 140,
          width: width ?? double.infinity,
          color: const Color(0xFFF1F5F9),
          alignment: Alignment.center,
          child: Icon(
            Icons.broken_image_outlined,
            color: textMuted,
            size: isCompact ? 28 : 36,
          ),
        ),
      );
    }

    return Image.network(
      url,
      fit: fit,
      width: width ?? double.infinity,
      height: height,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          height: height ?? 160,
          width: width ?? double.infinity,
          color: const Color(0xFFF1F5F9),
          alignment: Alignment.center,
          child: SizedBox(
            width: isCompact ? 22 : 28,
            height: isCompact ? 22 : 28,
            child: const CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(primaryNavy),
            ),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) => Container(
        height: height ?? 140,
        width: width ?? double.infinity,
        color: const Color(0xFFF1F5F9),
        alignment: Alignment.center,
        child: isCompact
            ? const Icon(Icons.broken_image_outlined, color: textMuted, size: 28)
            : const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.broken_image_outlined, color: textMuted, size: 36),
                  SizedBox(height: 6),
                  Text(
                    "Gagal memuat gambar",
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ],
              ),
      ),
    );
  }

  /// Membuka dialog modal preview modern lengkap dengan detail dokumen, cover, dan lampiran PDF
  void _showDetailDialog(BuildContext context, TravelDocument item) {
    final cleanDesc = _stripHtml(item.description);
    final cleanContent = _stripHtml(item.content);
    final hasCover = item.hasCover;
    final hasPdf = item.hasPdf;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: primaryDark.withValues(alpha: 0.65),
      builder: (modalCtx) {
        final screenWidth = MediaQuery.of(modalCtx).size.width;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(modalCtx).size.height * 0.90,
            maxWidth: 640,
          ),
          margin: EdgeInsets.only(
            left: screenWidth > 640 ? (screenWidth - 640) / 2 : 0,
            right: screenWidth > 640 ? (screenWidth - 640) / 2 : 0,
          ),
          decoration: const BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 20,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle Indicator
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: borderColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // Modal Top Navigation Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: accentGold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: accentGold.withValues(alpha: 0.4),
                          width: 1,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_open_rounded,
                            size: 13,
                            color: Color(0xFFB45309),
                          ),
                          SizedBox(width: 5),
                          Text(
                            "DOKUMEN PERJALANAN",
                            style: TextStyle(
                              color: Color(0xFFB45309),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Material(
                      color: const Color(0xFFF1F5F9),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(modalCtx),
                        child: const Padding(
                          padding: EdgeInsets.all(7),
                          child: Icon(
                            Icons.close_rounded,
                            size: 19,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: borderColor, height: 1),

              // Scrollable Document Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Judul Dokumen
                      Text(
                        item.title,
                        style: const TextStyle(
                          color: textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 22,
                          height: 1.3,
                        ),
                      ),
                      if (item.subTitle != null &&
                          item.subTitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: primaryNavy.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: primaryNavy.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Text(
                            item.subTitle!.trim(),
                            style: const TextStyle(
                              color: primaryNavy,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),

                      // Section Pratinjau Cover Dokumen
                      if (hasCover || !hasPdf) ...[
                        Row(
                          children: [
                            const Icon(
                              Icons.image_outlined,
                              size: 20,
                              color: primaryNavy,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              "Pratinjau Cover Dokumen",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            if (hasCover)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: successColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  "Ada Cover",
                                  style: TextStyle(
                                    color: successColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF94A3B8)
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  "Tanpa Cover",
                                  style: TextStyle(
                                    color: textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (hasCover) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.2,
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Stack(
                                children: [
                                  Container(
                                    constraints: const BoxConstraints(
                                      maxHeight: 280,
                                    ),
                                    width: double.infinity,
                                    child: _buildCoverImage(item.displayCover!),
                                  ),
                                  if (hasPdf)
                                    Positioned(
                                      bottom: 12,
                                      left: 12,
                                      child: Material(
                                        color: primaryDark.withValues(
                                          alpha: 0.85,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () =>
                                              _downloadImage(modalCtx, item),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.25),
                                                width: 1,
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.download_rounded,
                                                  color: accentGold,
                                                  size: 16,
                                                ),
                                                SizedBox(width: 5),
                                                Text(
                                                  "Unduh Cover",
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Positioned(
                                    bottom: 12,
                                    right: 12,
                                    child: Material(
                                      color:
                                          primaryDark.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(10),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () =>
                                            _openFullScreenImage(context, item),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: accentGold
                                                  .withValues(alpha: 0.5),
                                              width: 1,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.fullscreen_rounded,
                                                color: accentGold,
                                                size: 18,
                                              ),
                                              SizedBox(width: 6),
                                              Text(
                                                "Layar Penuh (Zoom)",
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ] else ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 24,
                              horizontal: 16,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: borderColor),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.image_not_supported_outlined,
                                  color: textMuted,
                                  size: 40,
                                ),
                                SizedBox(height: 10),
                                Text(
                                  "Dokumen ini tidak menyertakan berkas gambar cover.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: textSecondary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ],

                      // Section Lampiran File PDF (seperti di Web Dokumen-Dokumen)
                      if (hasPdf) ...[
                        Row(
                          children: [
                            const Icon(
                              Icons.picture_as_pdf_rounded,
                              size: 20,
                              color: roseText,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              "Lampiran Dokumen PDF",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: roseBg,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: roseBorder),
                              ),
                              child: const Text(
                                "PDF Terlampir",
                                style: TextStyle(
                                  color: roseText,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderColor, width: 1.2),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: roseBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: roseBorder),
                                    ),
                                    child: const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      color: roseText,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.displayPdfName,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        const Text(
                                          "File PDF terlampir",
                                          style: TextStyle(
                                            color: textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () =>
                                          _openPdf(modalCtx, item),
                                      icon: const Icon(
                                        Icons.open_in_new_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        "Buka PDF",
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: secondaryNavy,
                                        backgroundColor: surface,
                                        side: const BorderSide(
                                          color: borderColor,
                                          width: 1.2,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () =>
                                          _downloadPdf(modalCtx, item),
                                      icon: const Icon(
                                        Icons.download_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        "Unduh PDF",
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: secondaryNavy,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Ringkasan Deskripsi
                      if (cleanDesc.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    color: primaryNavy,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    "Deskripsi Dokumen",
                                    style: TextStyle(
                                      color: primaryNavy,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                cleanDesc,
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.55,
                                  color: textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // Konten Lengkap
                      if (cleanContent.isNotEmpty) ...[
                        const Text(
                          "Isi / Keterangan Dokumen",
                          style: TextStyle(
                            color: textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 16.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          cleanContent,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.6,
                            color: secondaryNavy,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      if (cleanDesc.isEmpty &&
                          cleanContent.isEmpty &&
                          !hasCover &&
                          !hasPdf)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            "Tidak ada uraian teks tambahan pada dokumen ini.",
                            style: TextStyle(
                              fontSize: 14,
                              fontStyle: FontStyle.italic,
                              color: textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Fixed Bottom Action Bar
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: surface,
                  border: const Border(top: BorderSide(color: borderColor)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      // Tombol Salin Teks
                      Expanded(
                        flex: 1,
                        child: OutlinedButton.icon(
                          onPressed: () => _copyDokumenText(modalCtx, item),
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text(
                            "Salin",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryNavy,
                            side: const BorderSide(
                              color: primaryNavy,
                              width: 1.2,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Tombol Utama Gold Accent (Unduh PDF bila ada PDF, atau Unduh Cover seperti Persiapan Diniyah)
                      Expanded(
                        flex: 2,
                        child: hasPdf
                            ? ElevatedButton.icon(
                                onPressed: () => _downloadPdf(modalCtx, item),
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 19,
                                  color: primaryDark,
                                ),
                                label: const Text(
                                  "Unduh PDF",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                    color: primaryDark,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: accentGold,
                                  foregroundColor: primaryDark,
                                  elevation: 0,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: const BorderSide(color: accentGold),
                                  ),
                                ),
                              )
                            : ElevatedButton.icon(
                                onPressed: hasCover
                                    ? () => _downloadImage(modalCtx, item)
                                    : null,
                                icon: Icon(
                                  Icons.download_rounded,
                                  size: 19,
                                  color: hasCover
                                      ? primaryDark
                                      : const Color(0xFF94A3B8),
                                ),
                                label: Text(
                                  "Unduh Cover",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                    color: hasCover
                                        ? primaryDark
                                        : const Color(0xFF94A3B8),
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: accentGold,
                                  disabledBackgroundColor:
                                      const Color(0xFFF1F5F9),
                                  foregroundColor: primaryDark,
                                  elevation: 0,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color: hasCover
                                          ? accentGold
                                          : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Membuka viewer gambar cover layar penuh dengan dukungan pinch-to-zoom interaktif
  void _openFullScreenImage(BuildContext context, TravelDocument item) {
    final coverUrl = item.displayCover;
    if (coverUrl == null || coverUrl.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (viewerCtx) => Scaffold(
          backgroundColor: primaryDark,
          appBar: AppBar(
            backgroundColor: primaryDark,
            elevation: 0,
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_back,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              onPressed: () => Navigator.pop(viewerCtx),
            ),
            title: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            centerTitle: true,
            actions: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: accentGold.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.download_rounded,
                    color: accentGold,
                    size: 20,
                  ),
                ),
                tooltip: "Unduh Cover",
                onPressed: () => _downloadImage(viewerCtx, item),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  panEnabled: true,
                  boundaryMargin: const EdgeInsets.all(24),
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: _buildCoverImage(coverUrl, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                        width: 1,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.pinch_rounded, color: accentGold, size: 16),
                        SizedBox(width: 8),
                        Text(
                          "Cubit layar untuk memperbesar (Zoom)",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Salin isi teks dokumen ke clipboard
  Future<void> _copyDokumenText(BuildContext ctx, TravelDocument item) async {
    final cleanDesc = _stripHtml(item.description);
    final cleanContent = _stripHtml(item.content);
    final textToCopy = [
      item.title,
      if (item.subTitle != null && item.subTitle!.trim().isNotEmpty)
        item.subTitle!.trim(),
      if (cleanDesc.isNotEmpty) cleanDesc,
      if (cleanContent.isNotEmpty) cleanContent,
      if (item.displayPdfUrl != null && item.displayPdfUrl!.startsWith('http'))
        "[Lampiran PDF]: ${item.displayPdfUrl!}",
      if (item.displayCover != null && item.displayCover!.startsWith('http'))
        "[Foto Cover]: ${item.displayCover!}",
    ].join('\n\n');

    await Clipboard.setData(ClipboardData(text: textToCopy));
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          backgroundColor: primaryNavy,
          content: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: accentGold, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dokumen berhasil disalin ke clipboard.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// Membuka file PDF di browser / aplikasi viewer eksternal (atau unduh bila base64)
  Future<void> _openPdf(BuildContext context, TravelDocument item) async {
    final pdfUrl = item.displayPdfUrl;
    if (pdfUrl == null || pdfUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: warningColor,
          content: const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dokumen ini tidak memiliki lampiran file PDF.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    if (pdfUrl.startsWith('data:')) {
      await _downloadPdf(context, item);
      return;
    }

    final uri = Uri.tryParse(pdfUrl);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: errorColor,
            content: const Text('Tautan file PDF tidak valid.'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
      return;
    }

    try {
      bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: errorColor,
            content: const Text(
              'Tidak dapat membuka file PDF. Coba gunakan tombol Unduh PDF.',
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint("Gagal membuka PDF: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: errorColor,
            content: Text('Gagal membuka file PDF: $e'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  /// Mengunduh file PDF (mendukung URL Supabase Storage dan Base64 Data URL)
  Future<void> _downloadPdf(BuildContext context, TravelDocument item) async {
    final pdfUrl = item.displayPdfUrl;
    if (pdfUrl == null || pdfUrl.isEmpty) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: primaryNavy,
        content: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(accentGold),
              ),
            ),
            SizedBox(width: 12),
            Text(
              'Sedang mengunduh file PDF...',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    try {
      Uint8List bytes;
      if (pdfUrl.startsWith('data:')) {
        final commaIdx = pdfUrl.indexOf(',');
        if (commaIdx == -1) throw Exception("Format PDF base64 tidak valid");
        final base64Str = pdfUrl.substring(commaIdx + 1).trim();
        bytes = base64Decode(base64Str);
      } else {
        final response = await http.get(Uri.parse(pdfUrl));
        if (response.statusCode != 200) {
          throw Exception(
            "Gagal mengunduh PDF dari server (Kode: ${response.statusCode})",
          );
        }
        bytes = response.bodyBytes;
      }

      String fileName;
      if (item.pdfName != null && item.pdfName!.trim().isNotEmpty) {
        final sanitized = item.pdfName!
            .replaceAll(RegExp(r'[^\w\s\-\.]'), '')
            .trim()
            .replaceAll(' ', '_');
        fileName = sanitized.toLowerCase().endsWith('.pdf')
            ? sanitized
            : '$sanitized.pdf';
      } else {
        final cleanTitle = item.title
            .replaceAll(RegExp(r'[^\w\s\-]'), '')
            .trim()
            .replaceAll(' ', '_');
        fileName =
            'Dokumen_${cleanTitle}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      }

      await downloadOrSaveFile(bytes, fileName);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: successColor,
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'PDF berhasil diunduh: $fileName',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint("Gagal mengunduh PDF: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: errorColor,
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Gagal mengunduh PDF: $e',
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  /// Mengunduh / menyimpan foto cover dokumen ke penyimpanan perangkat
  Future<void> _downloadImage(BuildContext context, TravelDocument item) async {
    final coverUrl = item.displayCover;
    if (coverUrl == null || coverUrl.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: warningColor,
          content: const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dokumen ini tidak memiliki file gambar cover untuk diunduh.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: primaryNavy,
        content: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(accentGold),
              ),
            ),
            SizedBox(width: 12),
            Text(
              'Sedang mengunduh berkas cover...',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    try {
      Uint8List bytes;
      if (coverUrl.startsWith('data:image/')) {
        final commaIdx = coverUrl.indexOf(',');
        if (commaIdx == -1) {
          throw Exception("Format gambar base64 tidak valid");
        }
        final base64Str = coverUrl.substring(commaIdx + 1).trim();
        bytes = base64Decode(base64Str);
      } else {
        final response = await http.get(Uri.parse(coverUrl));
        if (response.statusCode != 200) {
          throw Exception(
            "Gagal mengunduh cover dari server (Kode: ${response.statusCode})",
          );
        }
        bytes = response.bodyBytes;
      }

      final isPng = coverUrl.contains('image/png') ||
          coverUrl.toLowerCase().endsWith('.png');
      final ext = isPng ? 'png' : 'jpg';
      final cleanTitle = item.title
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .trim()
          .replaceAll(' ', '_');
      final fileName =
          'Cover_${cleanTitle}_${DateTime.now().millisecondsSinceEpoch}.$ext';

      await downloadOrSaveFile(bytes, fileName);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: successColor,
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Cover berhasil diunduh: $fileName',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint("Gagal mengunduh cover: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: errorColor,
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Gagal mengunduh cover: $e',
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryDark, primaryNavy],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_back, color: Colors.white, size: 18),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Dokumen - Dokumen",
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: Colors.white,
            fontSize: 19,
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.refresh_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            tooltip: "Muat Ulang Data",
            onPressed: _refresh,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        color: accentGold,
        backgroundColor: primaryDark,
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero Header Banner (seragam dengan Persiapan Diniyah)
              _buildHeroBanner(),

              // FutureBuilder Konten Data dari Supabase
              FutureBuilder<List<TravelDocument>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return _buildLoadingState();
                  }

                  if (snapshot.hasError) {
                    return _buildErrorState(snapshot.error.toString());
                  }

                  final list = snapshot.data ?? [];

                  if (list.isEmpty) {
                    return _buildEmptyState();
                  }

                  return _buildDokumenList(list);
                },
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  /// Hero Header Banner dengan ilustrasi kategori dan aksen gold (sama seperti Persiapan Diniyah)
  Widget _buildHeroBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [primaryDark, primaryNavy, secondaryNavy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: primaryDark.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            // Decorative background glowing accents
            Positioned(
              top: -30,
              right: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentGold.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              bottom: -40,
              left: -20,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.04),
                ),
              ),
            ),
            // Header Content
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Badge Chip
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: accentGold.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: accentGold.withValues(alpha: 0.45),
                              width: 1,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.folder_open_rounded,
                                color: accentGold,
                                size: 14,
                              ),
                              SizedBox(width: 5),
                              Text(
                                "DOKUMEN PERJALANAN",
                                style: TextStyle(
                                  color: accentGold,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          "Dokumen-Dokumen Perjalanan",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "Panduan dokumen perjalanan umrah & haji, lengkap dengan gambar cover hingga lampiran file PDF.",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Category illustration
                  Container(
                    width: 78,
                    height: 78,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.08),
                      border: Border.all(
                        color: accentGold.withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/diniyah/teknis.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.folder_copy_rounded,
                        color: accentGold,
                        size: 38,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// List Dokumen dengan header judul section (sama seperti Persiapan Diniyah)
  Widget _buildDokumenList(List<TravelDocument> list) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 2, right: 2),
            child: Row(
              children: [
                const Icon(
                  Icons.folder_copy_rounded,
                  size: 20,
                  color: primaryNavy,
                ),
                const SizedBox(width: 8),
                const Text(
                  "Daftar Dokumen",
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: primaryNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    "${list.length} Dokumen",
                    style: const TextStyle(
                      color: primaryNavy,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final item = list[index];
              return _buildDokumenCard(item);
            },
          ),
        ],
      ),
    );
  }

  /// Card Dokumen Horizontal: Cover di sebelah kiri, Teks di sebelah kanan, tombol aksi di bawah
  Widget _buildDokumenCard(TravelDocument item) {
    final cleanDesc = _stripHtml(item.description);
    final hasCover = item.hasCover;
    final hasPdf = item.hasPdf;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: primaryDark.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          splashColor: primaryNavy.withValues(alpha: 0.06),
          highlightColor: primaryNavy.withValues(alpha: 0.03),
          onTap: () => _showDetailDialog(context, item),
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Row utama: Cover di sebelah kiri, Teks di sebelah kanan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Gambar / Thumbnail Cover (Rounded Squircle 88x88)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                        child: hasCover
                            ? _buildCoverImage(
                                item.displayCover!,
                                fit: BoxFit.cover,
                                width: 88,
                                height: 88,
                              )
                            : Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [primaryDark, primaryNavy],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    hasPdf
                                        ? Icons.picture_as_pdf_rounded
                                        : Icons.folder_open_rounded,
                                    color: accentGold,
                                    size: 34,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Teks di bagian kanan
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Badges: Subjudul & PDF Terlampir
                          if ((item.subTitle != null &&
                                  item.subTitle!.trim().isNotEmpty) ||
                              hasPdf) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (item.subTitle != null &&
                                    item.subTitle!.trim().isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          primaryNavy.withValues(alpha: 0.07),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color:
                                            primaryNavy.withValues(alpha: 0.12),
                                      ),
                                    ),
                                    child: Text(
                                      item.subTitle!.trim(),
                                      style: const TextStyle(
                                        color: primaryNavy,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                if (hasPdf)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: roseBg,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: roseBorder),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.picture_as_pdf_rounded,
                                          size: 12,
                                          color: roseText,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          "PDF Terlampir",
                                          style: TextStyle(
                                            color: roseText,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                          ],

                          // Judul Dokumen
                          Text(
                            item.title,
                            style: const TextStyle(
                              color: textPrimary,
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),

                          const SizedBox(height: 6),

                          // Ringkasan Deskripsi Teks
                          if (cleanDesc.isNotEmpty)
                            Text(
                              cleanDesc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: textSecondary,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            )
                          else
                            const Text(
                              "Ketuk untuk membaca dokumen lengkap.",
                              style: TextStyle(
                                color: textMuted,
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                const Divider(color: borderColor, height: 1, thickness: 1),
                const SizedBox(height: 10),

                // Baris Tombol Aksi (seragam dengan Persiapan Diniyah + dukungan PDF seperti di Web)
                Row(
                  children: [
                    // Tombol Detail
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _showDetailDialog(context, item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: primaryNavy.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: primaryNavy.withValues(alpha: 0.15),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.visibility_outlined,
                              size: 17,
                              color: primaryNavy,
                            ),
                            SizedBox(width: 6),
                            Text(
                              "Detail",
                              style: TextStyle(
                                color: primaryNavy,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),

                    // Tombol Aksi Kanan: Buka PDF (jika ada PDF) atau Unduh Cover (seperti Persiapan Diniyah)
                    if (hasPdf) ...[
                      if (hasCover) ...[
                        Tooltip(
                          message: "Unduh Cover",
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _downloadImage(context, item),
                            child: Container(
                              padding: const EdgeInsets.all(8.5),
                              decoration: BoxDecoration(
                                color: accentGold.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: accentGold.withValues(alpha: 0.45),
                                ),
                              ),
                              child: const Icon(
                                Icons.download_rounded,
                                size: 18,
                                color: primaryDark,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      ElevatedButton.icon(
                        onPressed: () => _openPdf(context, item),
                        icon: const Icon(
                          Icons.open_in_new_rounded,
                          size: 17,
                          color: primaryDark,
                        ),
                        label: const Text(
                          "Buka PDF",
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: primaryDark,
                            letterSpacing: 0.2,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentGold,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: accentGold),
                          ),
                        ),
                      ),
                    ] else
                      ElevatedButton.icon(
                        onPressed: hasCover
                            ? () => _downloadImage(context, item)
                            : null,
                        icon: Icon(
                          Icons.download_rounded,
                          size: 18,
                          color:
                              hasCover ? primaryDark : const Color(0xFF94A3B8),
                        ),
                        label: Text(
                          "Unduh Cover",
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: hasCover
                                ? primaryDark
                                : const Color(0xFF94A3B8),
                            letterSpacing: 0.2,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentGold,
                          disabledBackgroundColor: const Color(0xFFF1F5F9),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: hasCover
                                  ? accentGold
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Clean Loading State
  Widget _buildLoadingState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60.0, horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: primaryNavy.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const CircularProgressIndicator(
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation<Color>(primaryNavy),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "Memuat Dokumen Perjalanan...",
              style: TextStyle(
                color: textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "Menyiapkan daftar dokumen dari database",
              style: TextStyle(
                color: textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Clean Error State
  Widget _buildErrorState(String errorMsg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 36.0),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: primaryDark.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: errorColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.error_outline_rounded,
                  size: 44,
                  color: errorColor,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                "Gagal Memuat Dokumen",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                errorMsg,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: textSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryNavy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _loadData,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  "Coba Lagi",
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Clean Empty State
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 36.0),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: primaryDark.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: primaryNavy.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.folder_open_rounded,
                  size: 46,
                  color: primaryNavy,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                "Belum Ada Dokumen",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                "Belum ada dokumen perjalanan yang tersedia di database. Tarik ke bawah untuk memuat ulang.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  color: textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryNavy,
                  side: const BorderSide(color: primaryNavy, width: 1.5),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  "Muat Ulang",
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
