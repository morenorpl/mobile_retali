import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/checklist_models.dart';
import '../models/itinerary_models.dart';
import '../models/notification_model.dart';

/// Penghubung logis antara jadwal Itinerary (beserta seluruh kegiatannya) dan
/// Ceklis Tugas ke sistem Notifikasi & Pengingat Retali.
class TaskNotificationBridge {
  static const String _localReadPrefix = 'retali_local_notif_read_';

  /// Batas waktu lewat maksimal agar tugas itinerary yang sudah lampau berhari-hari
  /// tidak menumpuk sebagai "Harus Dikerjakan".
  static const Duration pastGraceWindow = Duration(hours: 24);

  static String _readPrefsKey(String? userId) {
    final cleanUser = (userId != null && userId.isNotEmpty) ? userId : 'guest';
    return '$_localReadPrefix$cleanUser';
  }

  /// Muat daftar ID notifikasi lokal (itinerary/checklist) yang sudah dibaca user
  static Future<Set<String>> loadLocalReadIds(String? userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_readPrefsKey(userId)) ?? const [];
      return list.toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Tandai 1 notifikasi lokal sebagai sudah dibaca
  static Future<void> markLocalNotificationRead(
    String? userId,
    String notifId,
  ) async {
    if (notifId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _readPrefsKey(userId);
      final current = (prefs.getStringList(key) ?? const []).toSet();
      if (current.add(notifId)) {
        await prefs.setStringList(key, current.toList());
      }
    } catch (_) {}
  }

  /// Tandai banyak notifikasi lokal sekaligus sebagai sudah dibaca
  static Future<void> markManyLocalNotificationsRead(
    String? userId,
    Iterable<String> notifIds,
  ) async {
    final toAdd = notifIds.where((e) => e.isNotEmpty).toList();
    if (toAdd.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _readPrefsKey(userId);
      final current = (prefs.getStringList(key) ?? const []).toSet();
      final before = current.length;
      current.addAll(toAdd);
      if (current.length != before) {
        await prefs.setStringList(key, current.toList());
      }
    } catch (_) {}
  }

  /// Parse tanggal format "YYYY-MM-DD", "DD/MM/YYYY", atau ISO-8601 menjadi DateTime lokal (tanggal saja)
  static DateTime? _parseDateOnly(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    try {
      final parsed = DateTime.parse(trimmed);
      final local = parsed.isUtc ? parsed.toLocal() : parsed;
      return DateTime(local.year, local.month, local.day);
    } catch (_) {
      final dmy = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})$').firstMatch(trimmed);
      if (dmy != null) {
        final d = int.tryParse(dmy.group(1)!);
        final m = int.tryParse(dmy.group(2)!);
        final y = int.tryParse(dmy.group(3)!);
        if (d != null && m != null && y != null) {
          return DateTime(y, m, d);
        }
      }
      return null;
    }
  }

  /// Parse jam format "HH:mm", "HH.mm", atau "HH:mm:ss" menjadi (hour, minute)
  static ({int hour, int minute}) _parseTimeOrDefault(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return (hour: 8, minute: 0);
    }
    final cleaned = raw.trim().replaceAll('.', ':');
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(cleaned);
    if (match != null) {
      final h = int.tryParse(match.group(1)!) ?? 8;
      final m = int.tryParse(match.group(2)!) ?? 0;
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        return (hour: h, minute: m);
      }
    }
    return (hour: 8, minute: 0);
  }

  /// Resolusi tanggal hari itinerary (prioritas `day.date`, fallback `itinerary.startDate + (dayNumber - 1)`)
  static DateTime? resolveDayDate(Itinerary itinerary, ItineraryDay day) {
    final direct = _parseDateOnly(day.date);
    if (direct != null) return direct;

    final base = _parseDateOnly(itinerary.startDate);
    if (base != null) {
      final offset = day.dayNumber > 0 ? day.dayNumber - 1 : 0;
      return base.add(Duration(days: offset));
    }
    return null;
  }

  /// Resolusi tanggal & jam mulai 1 kegiatan itinerary
  static DateTime? resolveActivityStartDate(
    Itinerary itinerary,
    ItineraryDay day,
    ItineraryItem item,
  ) {
    final dayDate = resolveDayDate(itinerary, day);
    if (dayDate == null) return null;
    final time = _parseTimeOrDefault(item.time);
    return DateTime(
      dayDate.year,
      dayDate.month,
      dayDate.day,
      time.hour,
      time.minute,
    );
  }

  /// Konversi semua tugas/kegiatan pada daftar [Itinerary] menjadi [NotificationItem] secara logis:
  /// - Setiap kegiatan di setiap hari dikonversi dengan jadwal tanggal + jam kegiatan (`startDate`)
  /// - Kegiatan yang masih akan datang atau baru lewat <= 24 jam tetap masuk ke Notifikasi
  /// - Kegiatan lama yang sudah lewat > 24 jam tidak ikut menumpuk sebagai spam
  static List<NotificationItem> buildItineraryNotifications(
    List<Itinerary> itineraries, {
    Set<String> readIds = const {},
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final cutoff = current.subtract(pastGraceWindow);
    final List<NotificationItem> result = [];
    final Set<String> seenIds = {};

    for (final itinerary in itineraries) {
      final itineraryIdStr = itinerary.id.toString();
      final itineraryTitle = itinerary.title.trim().isNotEmpty
          ? itinerary.title.trim()
          : 'Itinerary Perjalanan';

      for (final day in itinerary.days) {
        final dayDate = resolveDayDate(itinerary, day);
        if (dayDate == null) continue;

        final dayCity = (day.city ?? '').trim();
        final dayLabel = dayCity.isNotEmpty
            ? 'Hari ${day.dayNumber} • $dayCity'
            : 'Hari ${day.dayNumber}';

        // Jika hari punya kegiatan, hubungkan SETIAP kegiatan sebagai notifikasi tugas
        if (day.items.isNotEmpty) {
          for (int i = 0; i < day.items.length; i++) {
            final item = day.items[i];
            final time = _parseTimeOrDefault(item.time);
            final scheduledStart = DateTime(
              dayDate.year,
              dayDate.month,
              dayDate.day,
              time.hour,
              time.minute,
            );

            // Lewati kegiatan lampau yang sudah lewat > 24 jam
            if (scheduledStart.isBefore(cutoff)) continue;

            // Tentukan perkiraan selesai dari kegiatan berikutnya di hari yang sama (jika lebih lambat)
            DateTime? scheduledEnd;
            if (i + 1 < day.items.length) {
              final nextTime = _parseTimeOrDefault(day.items[i + 1].time);
              final candidateEnd = DateTime(
                dayDate.year,
                dayDate.month,
                dayDate.day,
                nextTime.hour,
                nextTime.minute,
              );
              if (candidateEnd.isAfter(scheduledStart)) {
                scheduledEnd = candidateEnd;
              }
            }

            final rawActId = item.id.toString().trim();
            final actKey = rawActId.isNotEmpty ? rawActId : 'seq_${item.sequence}_$i';
            final notifId = 'itinerary_${itineraryIdStr}_d${day.dayNumber}_$actKey';
            if (!seenIds.add(notifId)) continue;

            final actTitle = (item.title ?? '').trim().isNotEmpty
                ? item.title!.trim()
                : 'Kegiatan $dayLabel';

            final location = (item.location ?? '').trim();
            final content = (item.content ?? '').trim();
            final msgParts = <String>[
              '$itineraryTitle ($dayLabel)',
              if (location.isNotEmpty) 'Lokasi: $location',
              if (content.isNotEmpty) content,
            ];

            final isRead = readIds.contains(notifId);

            result.add(
              NotificationItem(
                id: notifId,
                title: actTitle,
                message: msgParts.join('\n'),
                type: 'itinerary',
                isRead: isRead,
                createdAt: scheduledStart.isBefore(current)
                    ? scheduledStart
                    : current,
                startDate: scheduledStart,
                endDate: scheduledEnd,
                sourceId: itineraryIdStr,
                sourceLabel: 'Itinerary • Hari ${day.dayNumber}',
              ),
            );
          }
        } else {
          // Jika hari belum punya sub-item kegiatan, tetap buat pengingat agenda hari tsb (08:00)
          final scheduledStart = DateTime(
            dayDate.year,
            dayDate.month,
            dayDate.day,
            8,
            0,
          );
          if (scheduledStart.isBefore(cutoff)) continue;

          final notifId = 'itinerary_${itineraryIdStr}_d${day.dayNumber}_agenda';
          if (!seenIds.add(notifId)) continue;

          result.add(
            NotificationItem(
              id: notifId,
              title: '$itineraryTitle — $dayLabel',
              message: 'Agenda perjalanan $itineraryTitle untuk $dayLabel.',
              type: 'itinerary',
              isRead: readIds.contains(notifId),
              createdAt:
                  scheduledStart.isBefore(current) ? scheduledStart : current,
              startDate: scheduledStart,
              sourceId: itineraryIdStr,
              sourceLabel: 'Itinerary • Hari ${day.dayNumber}',
            ),
          );
        }
      }
    }

    return result;
  }

  /// Konversi tugas Checklist yang BELUM diselesaikan & belum ditutup menjadi [NotificationItem]:
  /// - Tugas yang sudah selesai (`submitted == true`) otomatis tidak muncul lagi
  /// - Tugas yang sudah ditutup (`status == 'ditutup'` / melewati `closesAt`) otomatis tidak menumpuk
  /// - Tugas yang akan dibuka (`belum_dibuka`) masuk ke filter "Sebelum" dan terjadwal H-24/H-12/saat buka
  /// - Tugas yang sedang dibuka (`dibuka`) & belum selesai masuk ke filter "Harus Dikerjakan"
  static List<NotificationItem> buildChecklistNotifications(
    List<ChecklistSummary> checklists, {
    Set<String> readIds = const {},
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final List<NotificationItem> result = [];
    final Set<String> seenIds = {};

    String fmt(DateTime dt) {
      try {
        return DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(dt);
      } catch (_) {
        return DateFormat('d MMM yyyy, HH:mm').format(dt);
      }
    }

    for (final ck in checklists) {
      if (ck.submitted) continue;
      if (ck.status == 'ditutup' || current.isAfter(ck.closesAt)) continue;

      final ckIdStr = ck.id.toString();
      final notifId = 'checklist_$ckIdStr';
      if (!seenIds.add(notifId)) continue;

      final title = ck.title.trim().isNotEmpty ? ck.title.trim() : 'Tugas Checklist';
      final message =
          'Tugas Ceklis Zero Complaint.\nDibuka: ${fmt(ck.opensAt)}\nBatas selesai: ${fmt(ck.closesAt)}';

      result.add(
        NotificationItem(
          id: notifId,
          title: title,
          message: message,
          type: 'checklist',
          isRead: readIds.contains(notifId),
          createdAt: ck.opensAt.isBefore(current) ? ck.opensAt : current,
          startDate: ck.opensAt,
          endDate: ck.closesAt,
          sourceId: ckIdStr,
          sourceLabel: 'Ceklis Tugas',
        ),
      );
    }

    return result;
  }
}
