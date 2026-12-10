import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_retali/models/checklist_models.dart';
import 'package:mobile_retali/models/itinerary_models.dart';
import 'package:mobile_retali/models/notification_model.dart';
import 'package:mobile_retali/screens/notifications.dart';
import 'package:mobile_retali/services/notification_service.dart';
import 'package:mobile_retali/services/task_notification_bridge.dart';

void main() {
  group('NotificationItem Status & Timing Tests', () {
    test('startDate null => status abuAbu', () {
      final item = NotificationItem(
        id: '1',
        title: 'Notif Tanpa Jadwal',
        message: 'Deskripsi',
        createdAt: DateTime.now(),
        startDate: null,
      );

      expect(item.status, NotificationStatus.abuAbu);
      expect(item.statusLabel, 'Belum Ada Peringatan');
      expect(item.dynamicReminderText, contains('belum masuk waktu pengingat'));
    });

    test('diffHours > 24 => status abuAbu', () {
      final futureDate = DateTime.now().add(const Duration(hours: 48));
      final item = NotificationItem(
        id: '2',
        title: 'Manasik Haji',
        message: 'Persiapan manasik',
        createdAt: DateTime.now(),
        startDate: futureDate,
      );

      expect(item.status, NotificationStatus.abuAbu);
      expect(item.statusLabel, 'Belum Ada Peringatan');
      expect(item.dynamicReminderText, contains('belum masuk waktu pengingat'));
    });

    test('12 < diffHours <= 24 => status hijau (Peringatan 24 Jam)', () {
      final futureDate = DateTime.now().add(const Duration(hours: 18));
      final item = NotificationItem(
        id: '3',
        title: 'Kumpul di Bandara',
        message: 'Terminal 3',
        createdAt: DateTime.now(),
        startDate: futureDate,
      );

      expect(item.status, NotificationStatus.hijau);
      expect(item.statusLabel, 'Peringatan 24 Jam');
      expect(item.dynamicReminderText, '24 jam lagi Kumpul di Bandara harus dilaksanakan');
    });

    test('0 < diffHours <= 12 => status kuning (Peringatan 12 Jam)', () {
      final futureDate = DateTime.now().add(const Duration(hours: 6));
      final item = NotificationItem(
        id: '4',
        title: 'Check-in Hotel Makkah',
        message: 'Lobi Hotel',
        createdAt: DateTime.now(),
        startDate: futureDate,
      );

      expect(item.status, NotificationStatus.kuning);
      expect(item.statusLabel, 'Peringatan 12 Jam');
      expect(item.dynamicReminderText, '12 jam lagi Check-in Hotel Makkah harus dilaksanakan');
    });

    test('diffHours <= 0 => status merah (Harus Dikerjakan)', () {
      final pastDate = DateTime.now().subtract(const Duration(minutes: 30));
      final item = NotificationItem(
        id: '5',
        title: 'Thawaf Wada',
        message: 'Mataf',
        createdAt: DateTime.now(),
        startDate: pastDate,
      );

      expect(item.status, NotificationStatus.merah);
      expect(item.statusLabel, 'Harus Dikerjakan');
      expect(item.dynamicReminderText, 'Saat ini Thawaf Wada harus dilaksanakan');
    });
  });

  group('NotificationService Unique Sounds per Status', () {
    test('each active status has a distinct sound asset and Android channel', () {
      final assets = {
        NotificationService.soundAssetForStatus(NotificationStatus.hijau),
        NotificationService.soundAssetForStatus(NotificationStatus.kuning),
        NotificationService.soundAssetForStatus(NotificationStatus.merah),
      };
      final channels = {
        NotificationService.channelIdForStatus(NotificationStatus.hijau),
        NotificationService.channelIdForStatus(NotificationStatus.kuning),
        NotificationService.channelIdForStatus(NotificationStatus.merah),
      };

      expect(assets.length, 3);
      expect(channels.length, 3);
      expect(
        NotificationService.soundAssetForStatus(NotificationStatus.merah),
        'sound/notif_saat_kegiatan.wav',
      );
      expect(
        NotificationService.soundAssetForStatus(NotificationStatus.kuning),
        'sound/notif_12jam.wav',
      );
      expect(
        NotificationService.soundAssetForStatus(NotificationStatus.hijau),
        'sound/notif_24jam.wav',
      );
    });

    test('triggers unique sound when new due notification arrives and when status upgrades to merah', () async {
      SharedPreferences.setMockInitialValues({});
      final played = <NotificationStatus>[];
      NotificationService.onPlaySoundOverride = (status) async {
        played.add(status);
      };
      addTearDown(() {
        NotificationService.onPlaySoundOverride = null;
      });

      final now = DateTime.now();

      // 1. Notif > 24 jam (abuAbu) -> belum waktunya, tidak bunyi
      await NotificationService.checkAndTriggerPendingNotifications(
        items: [
          NotificationItem(
            id: 'notif-future',
            title: 'Jadwal Lusa',
            message: 'Masih lama',
            createdAt: now,
            startDate: now.add(const Duration(hours: 40)),
          ),
        ],
      );
      expect(played, isEmpty);

      // 2. Notif baru masuk rentang 12 jam (kuning) -> bunyi suara kuning sekali
      final kuningItem = NotificationItem(
        id: 'notif-baru-1',
        title: 'Kumpul Lobi',
        message: 'Bawa paspor',
        createdAt: now,
        startDate: now.add(const Duration(hours: 3)),
      );
      await NotificationService.checkAndTriggerPendingNotifications(items: [kuningItem]);
      expect(played, [NotificationStatus.kuning]);

      // Cek ulang item sama di status sama -> tidak spam bunyi ulang
      await NotificationService.checkAndTriggerPendingNotifications(items: [kuningItem]);
      expect(played, [NotificationStatus.kuning]);

      // 3. Saat waktunya tiba (merah) -> bunyi suara merah 1x!
      final merahItem = kuningItem.copyWith(
        startDate: now.subtract(const Duration(seconds: 5)),
      );
      await NotificationService.checkAndTriggerPendingNotifications(items: [merahItem]);
      expect(played, [NotificationStatus.kuning, NotificationStatus.merah]);
    });

    test('schedules H-24h, H-12h, and exact Merah alarm for upcoming notification', () async {
      SharedPreferences.setMockInitialValues({});
      final scheduled = <NotificationStatus, DateTime>{};
      NotificationService.onScheduleOverride = (id, fireAt, status, title) async {
        expect(id, greaterThan(0));
        scheduled[status] = fireAt;
      };
      addTearDown(() {
        NotificationService.onScheduleOverride = null;
      });

      final futureStart = DateTime.now().add(const Duration(hours: 36));
      await NotificationService.scheduleUpcomingNotifications([
        NotificationItem(
          id: 'notif-alarm-test',
          title: 'Shalat Subuh Berjamaah',
          message: 'Kumpul di lobi',
          createdAt: DateTime.now(),
          startDate: futureStart,
        ),
      ]);

      expect(scheduled.keys, containsAll([
        NotificationStatus.hijau,
        NotificationStatus.kuning,
        NotificationStatus.merah,
      ]));
      expect(NotificationService.isAlarmStatus(NotificationStatus.merah), isTrue);
      expect(NotificationService.isAlarmStatus(NotificationStatus.kuning), isFalse);
      expect(NotificationService.isAlarmStatus(NotificationStatus.hijau), isFalse);
    });
  });

  group('NotificationsScreen UI & 3-Filter Tests', () {
    testWidgets(
      'hides Ringkasan Pengingat and filters by Semua, Harus Dikerjakan, and Sebelum',
      (tester) async {
        final now = DateTime.now();
        final sampleItems = [
          NotificationItem(
            id: 'n-merah',
            title: 'Briefing Sekarang',
            message: 'Mulai segera',
            createdAt: now,
            startDate: now.subtract(const Duration(minutes: 10)),
          ),
          NotificationItem(
            id: 'n-kuning',
            title: 'Persiapan 12 Jam',
            message: 'Cek paspor',
            createdAt: now,
            startDate: now.add(const Duration(hours: 6)),
          ),
          NotificationItem(
            id: 'n-hijau',
            title: 'Persiapan 24 Jam',
            message: 'Cek koper',
            createdAt: now,
            startDate: now.add(const Duration(hours: 18)),
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: NotificationsScreen(initialItems: sampleItems),
          ),
        );
        await tester.pumpAndSettle();

        // Ringkasan Pengingat sudah dihapus
        expect(find.text('Ringkasan Pengingat'), findsNothing);

        // Hanya 3 pilihan filter: Semua, Harus Dikerjakan, Sebelum
        expect(find.text('Semua'), findsOneWidget);
        expect(find.text('Harus Dikerjakan'), findsWidgets);
        expect(find.text('Sebelum'), findsOneWidget);
        expect(find.text('Saat Harus Dikerjakan'), findsNothing);
        expect(find.text('12 Jam'), findsNothing);
        expect(find.text('24 Jam'), findsNothing);

        // Default Semua menampilkan seluruh 3 notifikasi
        expect(find.text('Briefing Sekarang'), findsOneWidget);
        expect(find.text('Persiapan 12 Jam'), findsOneWidget);
        expect(find.text('Persiapan 24 Jam'), findsOneWidget);

        // Filter: Harus Dikerjakan (hanya merah)
        await tester.tap(find.text('Harus Dikerjakan').first);
        await tester.pumpAndSettle();
        expect(find.text('Briefing Sekarang'), findsOneWidget);
        expect(find.text('Persiapan 12 Jam'), findsNothing);
        expect(find.text('Persiapan 24 Jam'), findsNothing);

        // Filter: Sebelum (kuning & hijau, warna notif tetap sesuai masing-masing)
        await tester.tap(find.text('Sebelum'));
        await tester.pumpAndSettle();
        expect(find.text('Briefing Sekarang'), findsNothing);
        expect(find.text('Persiapan 12 Jam'), findsOneWidget);
        expect(find.text('Persiapan 24 Jam'), findsOneWidget);
        expect(find.text('Peringatan 12 Jam'), findsOneWidget);
        expect(find.text('Peringatan 24 Jam'), findsOneWidget);
      },
    );

    testWidgets(
      'displays Itinerary and Ceklis Tugas badges and Buka Itinerary button in detail modal',
      (tester) async {
        final now = DateTime.now();
        final itineraryNotif = NotificationItem(
          id: 'itinerary_it-1_d1_act-1',
          title: 'Keberangkatan dari Bandara',
          message: 'Umrah Reguler (Hari 1 • Jakarta)\nLokasi: Terminal 3',
          type: 'itinerary',
          createdAt: now,
          startDate: now.add(const Duration(hours: 4)),
          sourceId: 'it-1',
          sourceLabel: 'Itinerary • Hari 1',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: NotificationsScreen(initialItems: [itineraryNotif]),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Itinerary • Hari 1'), findsOneWidget);
        expect(find.text('Keberangkatan dari Bandara'), findsOneWidget);

        await tester.tap(find.text('Keberangkatan dari Bandara'));
        await tester.pumpAndSettle();

        expect(find.text('Buka Itinerary'), findsOneWidget);
      },
    );
  });

  group('TaskNotificationBridge (Itinerary & Checklist -> Notifications)', () {
    test('connects all active/upcoming itinerary activities and skips expired (>24h past)', () {
      final now = DateTime(2026, 12, 10, 14, 0);
      final itinerary = Itinerary(
        id: 'it-umrah-1',
        title: 'Umrah Desember',
        tourLeader: 'Ustadz Ahmad',
        startDate: '2026-12-08',
        days: [
          // Hari 1 (2 hari lalu -> expired > 24 jam, harus dilewati)
          ItineraryDay(
            id: 'd1',
            dayNumber: 1,
            date: '2026-12-08',
            city: 'Jakarta',
            items: [
              ItineraryItem(
                id: 'act-old',
                sequence: 1,
                time: '08:00',
                title: 'Kumpul Lama',
              ),
            ],
          ),
          // Hari 3 (hari ini, 12:00 -> baru lewat 2 jam => Harus Dikerjakan; 18:00 -> 4 jam lagi => 12 Jam)
          ItineraryDay(
            id: 'd3',
            dayNumber: 3,
            date: '2026-12-10',
            city: 'Madinah',
            items: [
              ItineraryItem(
                id: 'act-now',
                sequence: 1,
                time: '12:00',
                title: 'Check-in Hotel Madinah',
                location: 'Hotel Nabawi',
                content: 'Pembagian kunci kamar',
              ),
              ItineraryItem(
                id: 'act-evening',
                sequence: 2,
                time: '18:00',
                title: 'Ziarah Raudhah',
                location: 'Masjid Nabawi',
              ),
            ],
          ),
          // Hari 4 (tanpa day.date -> otomatis dihitung dari startDate + 3 hari = 2026-12-11)
          ItineraryDay(
            id: 'd4',
            dayNumber: 4,
            city: 'Makkah',
            items: [
              ItineraryItem(
                id: 'act-next',
                sequence: 1,
                time: '09:00',
                title: 'Miqat Bir Ali',
              ),
            ],
          ),
        ],
      );

      final notifs = TaskNotificationBridge.buildItineraryNotifications(
        [itinerary],
        readIds: {'itinerary_it-umrah-1_d3_act-now'},
        now: now,
      );

      // Kegiatan lama dilewati, 3 kegiatan aktif/mendatang terhubung semua
      expect(notifs.length, 3);
      expect(notifs.any((n) => n.title == 'Kumpul Lama'), isFalse);

      final checkIn = notifs.firstWhere((n) => n.title == 'Check-in Hotel Madinah');
      expect(checkIn.isItinerary, isTrue);
      expect(checkIn.isRead, isTrue);
      expect(checkIn.sourceId, 'it-umrah-1');
      expect(checkIn.sourceLabel, 'Itinerary • Hari 3');
      expect(checkIn.startDate, DateTime(2026, 12, 10, 12, 0));
      expect(checkIn.endDate, DateTime(2026, 12, 10, 18, 0));
      expect(checkIn.message, contains('Hotel Nabawi'));

      final miqat = notifs.firstWhere((n) => n.title == 'Miqat Bir Ali');
      expect(miqat.startDate, DateTime(2026, 12, 11, 9, 0));
      expect(miqat.sourceLabel, 'Itinerary • Hari 4');
    });

    test('connects only active & upcoming unsubmitted checklists', () {
      final now = DateTime(2026, 12, 10, 14, 0);
      final checklists = [
        ChecklistSummary(
          id: 'ck-open',
          title: 'Ceklis Koper',
          opensAt: now.subtract(const Duration(hours: 1)),
          closesAt: now.add(const Duration(hours: 5)),
          status: 'dibuka',
        ),
        ChecklistSummary(
          id: 'ck-upcoming',
          title: 'Ceklis Paspor',
          opensAt: now.add(const Duration(hours: 6)),
          closesAt: now.add(const Duration(hours: 18)),
          status: 'belum_dibuka',
        ),
        ChecklistSummary(
          id: 'ck-done',
          title: 'Ceklis Sudah Selesai',
          opensAt: now.subtract(const Duration(hours: 2)),
          closesAt: now.add(const Duration(hours: 5)),
          status: 'dibuka',
          doneAt: now.subtract(const Duration(minutes: 30)),
        ),
        ChecklistSummary(
          id: 'ck-closed',
          title: 'Ceklis Ditutup',
          opensAt: now.subtract(const Duration(hours: 10)),
          closesAt: now.subtract(const Duration(hours: 1)),
          status: 'ditutup',
        ),
      ];

      final notifs = TaskNotificationBridge.buildChecklistNotifications(
        checklists,
        now: now,
      );

      expect(notifs.length, 2);
      expect(notifs.map((e) => e.title), containsAll(['Ceklis Koper', 'Ceklis Paspor']));
      expect(notifs.every((e) => e.isChecklist && e.sourceLabel == 'Ceklis Tugas'), isTrue);
    });

    test('persists local read status for itinerary/checklist notifications', () async {
      SharedPreferences.setMockInitialValues({});
      await TaskNotificationBridge.markLocalNotificationRead('u1', 'itinerary_1_d1_a1');
      await TaskNotificationBridge.markManyLocalNotificationsRead('u1', [
        'itinerary_1_d1_a2',
        'checklist_99',
      ]);

      final readIds = await TaskNotificationBridge.loadLocalReadIds('u1');
      expect(readIds, containsAll(['itinerary_1_d1_a1', 'itinerary_1_d1_a2', 'checklist_99']));
    });
  });
}
