import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_retali/models/checklist_models.dart';
import 'package:mobile_retali/screens/tugas_ceklis/checklist_detail_screen.dart';
import 'package:mobile_retali/services/tugas_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ChecklistDetail buildSampleDetail({bool submitted = false}) {
    final now = DateTime.now();
    return ChecklistDetail(
      id: 'assign-test-2',
      assignmentId: 'assign-test-2',
      taskId: 'task-test-2',
      title: 'test2',
      opensAt: now.subtract(const Duration(hours: 2)),
      closesAt: now.add(const Duration(hours: 12)),
      status: 'dibuka',
      submitted: submitted,
      questions: [
        ChecklistQuestion(id: 'q-1', orderNo: 1, text: 'test'),
        ChecklistQuestion(id: 'q-2', orderNo: 2, text: 'tester'),
      ],
    );
  }

  testWidgets(
    'inline checklist saves single checked item across page exit and app reopen without completing task',
    (tester) async {
      SharedPreferences.setMockInitialValues({'user_id': 'user-torik'});
      final detail = buildSampleDetail();

      // 1. Buka halaman detail checklist pertama kali
      await tester.pumpWidget(
        MaterialApp(
          home: ChecklistDetailScreen(
            checklistId: detail.id,
            title: detail.title,
            initialDetail: detail,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pastikan tombol "Kerjakan Checklist" sudah tidak ada
      expect(find.text('Kerjakan Checklist'), findsNothing);
      expect(find.text('0/2 Diceklis'), findsOneWidget);
      expect(find.text('Selesaikan Checklist (0/2)'), findsOneWidget);

      // Tombol Selesaikan Checklist masih nonaktif
      final submitBtnBefore = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(submitBtnBefore.onPressed, isNull);

      // 2. Ceklis soal pertama saja ("test")
      await tester.tap(find.text('test'));
      await tester.pumpAndSettle();

      expect(find.text('1/2 Diceklis'), findsOneWidget);
      expect(find.text('Selesaikan Checklist (1/2)'), findsOneWidget);

      // Masih belum selesai karena baru 1 dari 2
      final submitBtnPartial = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(submitBtnPartial.onPressed, isNull);

      // Pastikan tersimpan di SharedPreferences (tetap ada walau keluar app)
      final localCount = await TugasService.getLocalCheckedCount(
        detail.id,
        assignmentId: detail.assignmentId,
      );
      expect(localCount, 1);

      // 3. Simulasikan keluar halaman / tutup dan buka ulang aplikasi (rebuild widget baru)
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          home: ChecklistDetailScreen(
            checklistId: detail.id,
            title: detail.title,
            initialDetail: detail,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Soal pertama tetap tercentang dan tugas tetap belum selesai
      expect(find.text('1/2 Diceklis'), findsOneWidget);
      expect(find.text('Selesaikan Checklist (1/2)'), findsOneWidget);

      // 4. Ceklis soal kedua ("tester") -> semua soal terceklis, tombol Selesaikan aktif
      await tester.tap(find.text('tester'));
      await tester.pumpAndSettle();

      expect(find.text('2/2 Diceklis'), findsOneWidget);
      expect(find.text('Selesaikan Checklist'), findsOneWidget);

      final submitBtnReady = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(submitBtnReady.onPressed, isNotNull);
    },
  );

  test('unchecking an item persists empty list so it stays unchecked on reload', () async {
    SharedPreferences.setMockInitialValues({'user_id': 'user-torik'});

    await TugasService.saveChecklistCheckedIds(
      'assign-99',
      {'q-1'},
      assignmentId: 'assign-99',
      syncRemote: false,
    );
    expect(
      await TugasService.loadChecklistCheckedIds('assign-99', assignmentId: 'assign-99'),
      {'q-1'},
    );

    await TugasService.saveChecklistCheckedIds(
      'assign-99',
      <String>{},
      assignmentId: 'assign-99',
      syncRemote: false,
    );
    expect(
      await TugasService.loadChecklistCheckedIds('assign-99', assignmentId: 'assign-99'),
      isEmpty,
    );
  });
}
