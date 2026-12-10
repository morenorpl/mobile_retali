import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/tugas_service.dart';
import '../../models/checklist_models.dart';

class ChecklistDetailScreen extends StatefulWidget {
  final dynamic checklistId;
  final String? title;
  final ChecklistSummary? summary;

  /// Optional pre-loaded detail (useful for widget tests)
  final ChecklistDetail? initialDetail;

  const ChecklistDetailScreen({
    super.key,
    required this.checklistId,
    this.title,
    this.summary,
    this.initialDetail,
  });

  @override
  State<ChecklistDetailScreen> createState() => _ChecklistDetailScreenState();
}

class _ChecklistDetailScreenState extends State<ChecklistDetailScreen> {
  ChecklistDetail? _detail;
  Set<String> _checkedIds = {};
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  bool _hasCompleted = false;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final detail = widget.initialDetail ??
          await TugasService.getChecklistDetail(widget.checklistId);

      final savedChecked = await TugasService.loadChecklistCheckedIds(
        widget.checklistId,
        assignmentId: detail.assignmentId,
        questions: detail.questions,
        isSubmitted: detail.submitted,
      );

      // Pastikan hanya ID soal yang ada di daftar pertanyaan saat ini yang dihitung
      final validIds = detail.questions.map((q) => q.id.toString()).toSet();
      final filteredChecked = savedChecked.intersection(validIds);

      if (!mounted) return;
      setState(() {
        _detail = detail;
        _checkedIds = filteredChecked;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleQuestion(ChecklistQuestion question) async {
    final detail = _detail;
    if (detail == null || !detail.canWork || _isSubmitting) return;

    final qId = question.id.toString();
    final willCheck = !_checkedIds.contains(qId);

    setState(() {
      if (willCheck) {
        _checkedIds.add(qId);
      } else {
        _checkedIds.remove(qId);
      }
    });

    // Simpan langsung ke SharedPreferences (+ sync parsial ke Supabase)
    // tanpa mengubah status tugas menjadi selesai.
    await TugasService.saveChecklistCheckedIds(
      widget.checklistId,
      Set<String>.from(_checkedIds),
      assignmentId: detail.assignmentId,
      toggledQuestionId: qId,
      isChecked: willCheck,
    );
  }

  Future<void> _submitChecklist() async {
    final detail = _detail;
    if (detail == null || !detail.canWork || _isSubmitting) return;

    final questions = detail.questions;
    final allChecked = questions.isNotEmpty &&
        questions.every((q) => _checkedIds.contains(q.id.toString()));
    if (!allChecked) return;

    setState(() => _isSubmitting = true);

    final payload = questions
        .map((q) => {
              'checklist_question_id': q.id,
              'value': 'sudah',
            })
        .toList();

    try {
      final prefs = await SharedPreferences.getInstance();
      final namaPetugas = prefs.getString('name') ??
          prefs.getString('username') ??
          prefs.getString('nama') ??
          'Petugas';

      await TugasService.submitChecklist(
        checklistId: detail.id,
        namaPetugas: namaPetugas,
        answers: payload,
      );

      await TugasService.clearChecklistDraft(
        widget.checklistId,
        assignmentId: detail.assignmentId,
      );

      _hasCompleted = true;
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyelesaikan checklist: $e'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() => _isSubmitting = false);
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '-';
    return DateFormat('d/M/yyyy, HH.mm.ss').format(dt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        // Progress sudah langsung tersimpan setiap kali checkbox ditekan
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF9FAFB),
        appBar: AppBar(
          title: Text(
            widget.title ?? _detail?.title ?? 'Detail Checklist',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context, _hasCompleted),
          ),
          foregroundColor: Colors.white,
          backgroundColor: const Color(0xFF1B3167),
          iconTheme: const IconThemeData(color: Colors.white),
          centerTitle: true,
          elevation: 0,
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(
                Color(0xFF1B3167),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Memuat detail checklist...',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 56,
                color: Colors.red[400],
              ),
              const SizedBox(height: 16),
              const Text(
                'Gagal Memuat Detail',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loadDetail,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1B3167),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final detail = _detail;
    if (detail == null) {
      return const Center(child: Text('Data tidak ditemukan'));
    }

    final opensAt = detail.opensAt ?? widget.summary?.opensAt;
    final closesAt = detail.closesAt ?? widget.summary?.closesAt;
    final questions = detail.questions;
    final totalQuestions = questions.length;
    final checkedCount = questions
        .where((q) => _checkedIds.contains(q.id.toString()))
        .length;
    final canEdit = detail.canWork && !_isSubmitting;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            children: [
              // ================= 1. JUDUL TUGAS =================
              const Text(
                'JUDUL TUGAS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6B7280),
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                detail.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF111827),
                  height: 1.25,
                ),
              ),
              if (detail.description != null &&
                  detail.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  detail.description!,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[700],
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // ================= 2. CARD WAKTU BUKA & WAKTU TUTUP =================
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFE5E7EB),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WAKTU BUKA',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF6B7280),
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _formatDateTime(opensAt),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WAKTU TUTUP',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF6B7280),
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _formatDateTime(closesAt),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ================= 3. DAFTAR PERTANYAAN + CEKLIS LANGSUNG =================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'DAFTAR PERTANYAAN ($totalQuestions SOAL)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF6B7280),
                      letterSpacing: 0.8,
                    ),
                  ),
                  if (totalQuestions > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: checkedCount == totalQuestions
                            ? const Color(0xFFECFDF5)
                            : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: checkedCount == totalQuestions
                              ? const Color(0xFFA7F3D0)
                              : const Color(0xFFBFDBFE),
                        ),
                      ),
                      child: Text(
                        '$checkedCount/$totalQuestions Diceklis',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: checkedCount == totalQuestions
                              ? const Color(0xFF15803D)
                              : const Color(0xFF1B3167),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFE5E7EB),
                    width: 1.2,
                  ),
                ),
                child: questions.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'Tidak ada pertanyaan dalam tugas ini',
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: List.generate(questions.length, (i) {
                          final q = questions[i];
                          final isChecked =
                              _checkedIds.contains(q.id.toString());

                          return Container(
                            margin: EdgeInsets.only(
                              bottom: i == questions.length - 1 ? 0 : 10,
                            ),
                            decoration: BoxDecoration(
                              color: isChecked
                                  ? const Color(0xFFF0FDF4)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isChecked
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFE5E7EB),
                                width: isChecked ? 1.4 : 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.02),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap:
                                    canEdit ? () => _toggleQuestion(q) : null,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Text(
                                        '${i + 1}. ',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFD97706),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          q.text,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            color: isChecked
                                                ? const Color(0xFF14532D)
                                                : const Color(0xFF1F2937),
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 180),
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: isChecked
                                              ? const Color(0xFF16A34A)
                                              : (canEdit
                                                  ? Colors.white
                                                  : const Color(0xFFF3F4F6)),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isChecked
                                                ? const Color(0xFF16A34A)
                                                : (canEdit
                                                    ? const Color(0xFF94A3B8)
                                                    : const Color(0xFFD1D5DB)),
                                            width: 2,
                                          ),
                                        ),
                                        child: isChecked
                                            ? const Icon(
                                                Icons.check_rounded,
                                                color: Colors.white,
                                                size: 19,
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
              ),

              if (detail.submitted) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF16A34A),
                        size: 24,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Checklist ini sudah berhasil diselesaikan',
                          style: TextStyle(
                            color: Color(0xFF15803D),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (detail.canWork &&
                  checkedCount > 0 &&
                  checkedCount < totalQuestions) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.bookmark_added_rounded,
                        color: Color(0xFFD97706),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Progress ($checkedCount/$totalQuestions) tersimpan otomatis. Lengkapi semua ceklis untuk menyelesaikan tugas.',
                          style: const TextStyle(
                            color: Color(0xFF92400E),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),
            ],
          ),
        ),

        // ================= 4. BOTTOM STATUS / SELESAIKAN BUTTON =================
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: _buildBottomBar(detail, checkedCount, totalQuestions),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBar(
    ChecklistDetail detail,
    int checkedCount,
    int totalQuestions,
  ) {
    if (detail.submitted) {
      return Container(
        height: 52,
        decoration: BoxDecoration(
          color: const Color(0xFF16A34A),
          borderRadius: BorderRadius.circular(26),
        ),
        alignment: Alignment.center,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              'Checklist Sudah Diselesaikan',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    if (detail.status == 'belum_dibuka') {
      return Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.grey[400],
          borderRadius: BorderRadius.circular(26),
        ),
        alignment: Alignment.center,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              'Belum Dibuka',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    if (detail.status == 'ditutup') {
      return Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.grey[400],
          borderRadius: BorderRadius.circular(26),
        ),
        alignment: Alignment.center,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_clock_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              'Sudah Ditutup',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    final allChecked = totalQuestions > 0 && checkedCount == totalQuestions;

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: allChecked && !_isSubmitting ? _submitChecklist : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF16A34A),
          disabledBackgroundColor: Colors.grey[300],
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.grey[600],
          elevation: allChecked ? 2 : 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: _isSubmitting
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    allChecked
                        ? Icons.check_circle_rounded
                        : Icons.checklist_rounded,
                    size: 21,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    allChecked
                        ? 'Selesaikan Checklist'
                        : 'Selesaikan Checklist ($checkedCount/$totalQuestions)',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
