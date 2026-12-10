import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/notification_model.dart';
import 'api_service.dart';
import 'supabase_service.dart';

/// Top-level background handler untuk tombol aksi notifikasi (misal "Matikan Alarm")
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) {
  if (notificationResponse.actionId == NotificationService.actionStopAlarm) {
    NotificationService.stopAlarm(notificationId: notificationResponse.id);
  }
}

class NotificationService {
  // Channel pengingat biasa (24 Jam & 12 Jam) dengan suara chime unik
  static const String channelId24Jam = 'retali_notif_24jam_v2';
  static const String channelName24Jam = 'Pengingat 24 Jam';
  static const String soundRaw24Jam = 'notif_24jam';

  static const String channelId12Jam = 'retali_notif_12jam_v2';
  static const String channelName12Jam = 'Pengingat 12 Jam';
  static const String soundRaw12Jam = 'notif_12jam';

  // Channel ALARM PENUH khusus "Saat Harus Dikerjakan" (Merah):
  // audioAttributesUsage = alarm, fullScreenIntent, FLAG_INSISTENT (dering berulang)
  static const String channelIdSaatKegiatan = 'retali_alarm_saat_kegiatan_v3';
  static const String channelNameSaatKegiatan = 'Alarm Harus Dikerjakan';
  static const String soundRawSaatKegiatan = 'notif_saat_kegiatan';

  // Channel visual foreground untuk pengingat biasa (suara diputar via AudioPlayer tanpa gema ganda)
  static const String channelIdForegroundVisual = 'retali_notif_fg_visual_v2';
  static const String channelNameForegroundVisual = 'Notifikasi Dalam Aplikasi';

  // ID legacy preview alarm agar dibersihkan otomatis dari panel notifikasi
  static const int _legacyUpcomingAlarmNotificationId = 900001;

  // Action ID untuk mematikan alarm
  static const String actionStopAlarm = 'STOP_ALARM_ACTION';

  // Pola getar alarm (jeda, getar, jeda, getar, ...)
  static final Int64List _alarmVibrationPattern =
      Int64List.fromList([0, 600, 300, 600, 300, 800]);

  // Alias backward-compatible
  static const String channelId = channelIdSaatKegiatan;
  static const String channelName = channelNameSaatKegiatan;

  static final FlutterLocalNotificationsPlugin _flnp =
      FlutterLocalNotificationsPlugin();
  static AudioPlayer? _soundPlayer;
  static RealtimeChannel? _supabaseRealtimeChannel;
  static Timer? _checkScheduleTimer;
  static final List<VoidCallback> _listeners = [];
  static int _notifCounter = 0;
  static bool _isChecking = false;
  static bool _initialized = false;
  static bool _tzInitialized = false;

  static const String _scheduledIdsPrefKey = 'retali_scheduled_notif_ids_v3';

  @visibleForTesting
  static Future<void> Function(NotificationStatus status)? onPlaySoundOverride;

  @visibleForTesting
  static Future<void> Function(
    int id,
    DateTime scheduledAt,
    NotificationStatus status,
    String title,
  )? onScheduleOverride;

  static void addListener(VoidCallback cb) {
    if (!_listeners.contains(cb)) _listeners.add(cb);
  }

  static void removeListener(VoidCallback cb) {
    _listeners.remove(cb);
  }

  static void notifyAppListeners() {
    for (final cb in List<VoidCallback>.from(_listeners)) {
      try {
        cb();
      } catch (e) {
        debugPrint("⚠️ Error calling notification listener: $e");
      }
    }
  }

  static bool get _isAppInForeground {
    try {
      final state = WidgetsBinding.instance.lifecycleState;
      return state == null ||
          state == AppLifecycleState.resumed ||
          state == AppLifecycleState.inactive;
    } catch (_) {
      return true;
    }
  }

  static void _ensureTimezoneInitialized() {
    if (_tzInitialized) return;
    tz_data.initializeTimeZones();
    _tzInitialized = true;
  }

  /// Mendapatkan ID channel Android sesuai status notifikasi
  static String channelIdForStatus(NotificationStatus status) {
    switch (status) {
      case NotificationStatus.merah:
        return channelIdSaatKegiatan;
      case NotificationStatus.kuning:
        return channelId12Jam;
      case NotificationStatus.hijau:
      case NotificationStatus.abuAbu:
        return channelId24Jam;
    }
  }

  /// Mendapatkan nama channel Android sesuai status notifikasi
  static String channelNameForStatus(NotificationStatus status) {
    switch (status) {
      case NotificationStatus.merah:
        return channelNameSaatKegiatan;
      case NotificationStatus.kuning:
        return channelName12Jam;
      case NotificationStatus.hijau:
      case NotificationStatus.abuAbu:
        return channelName24Jam;
    }
  }

  /// Nama raw resource Android (`res/raw/<name>.wav`) sesuai status notifikasi
  static String rawSoundNameForStatus(NotificationStatus status) {
    switch (status) {
      case NotificationStatus.merah:
        return soundRawSaatKegiatan;
      case NotificationStatus.kuning:
        return soundRaw12Jam;
      case NotificationStatus.hijau:
      case NotificationStatus.abuAbu:
        return soundRaw24Jam;
    }
  }

  /// Path asset audio (untuk AudioPlayer AssetSource) sesuai status notifikasi
  static String soundAssetForStatus(NotificationStatus status) {
    return 'sound/${rawSoundNameForStatus(status)}.wav';
  }

  /// Apakah status ini menggunakan mode Alarm Penuh (dering berulang + full-screen intent)
  static bool isAlarmStatus(NotificationStatus status) =>
      status == NotificationStatus.merah;

  /// ID deterministik untuk jadwal AlarmManager OS agar update jadwal tidak duplikat
  static int scheduledNotificationId(
    String itemId,
    NotificationStatus status,
  ) {
    int hash = 0;
    final key = '${itemId}_${status.name}';
    for (int i = 0; i < key.length; i++) {
      hash = ((hash * 31) + key.codeUnitAt(i)) & 0x3fffffff;
    }
    // Hindari ID 0
    return hash == 0 ? 1 : hash;
  }

  /// Memutar suara unik notifikasi 1x (untuk 24 Jam, 12 Jam, dan preview suara)
  static Future<void> playNotificationSound(NotificationStatus status) async {
    if (onPlaySoundOverride != null) {
      await onPlaySoundOverride!(status);
      return;
    }
    try {
      _soundPlayer ??= AudioPlayer()
        ..setReleaseMode(ReleaseMode.stop)
        ..setVolume(1.0);
      await _soundPlayer!.setReleaseMode(ReleaseMode.stop);
      await _soundPlayer!.setVolume(1.0);
      if (_soundPlayer!.state == PlayerState.playing) {
        await _soundPlayer!.stop();
      }
      await _soundPlayer!.play(AssetSource(soundAssetForStatus(status)));
    } catch (e) {
      debugPrint('⚠️ [NotificationService] Gagal memutar sound notifikasi: $e');
    }
  }

  /// Memutar suara ALARM 1x khusus Saat Harus Dikerjakan (Merah)
  static Future<void> playAlarmOnce() async {
    await playNotificationSound(NotificationStatus.merah);
  }

  /// Hentikan suara alarm & tutup notifikasi alarm aktif
  static Future<void> stopAlarm({int? notificationId}) async {
    try {
      if (_soundPlayer != null && _soundPlayer!.state == PlayerState.playing) {
        await _soundPlayer!.stop();
      }
    } catch (e) {
      debugPrint('⚠️ [NotificationService] Gagal menghentikan alarm player: $e');
    }

    if (notificationId != null && !kIsWeb && _initialized) {
      try {
        await _flnp.cancel(notificationId);
      } catch (_) {}
    }
  }

  /// Bangun NotificationDetails sesuai status (Alarm penuh untuk Merah, chime biasa untuk 24J/12J)
  static NotificationDetails _buildNotificationDetails({
    required NotificationStatus status,
    required bool silentForegroundBanner,
  }) {
    final isAlarm = isAlarmStatus(status);
    final rawSound = rawSoundNameForStatus(status);

    if (isAlarm) {
      // Mode ALARM (bunyi 1x di channel Alarm, getar, tembus layar kunci)
      return NotificationDetails(
        android: AndroidNotificationDetails(
          silentForegroundBanner
              ? channelIdForegroundVisual
              : channelIdSaatKegiatan,
          silentForegroundBanner
              ? channelNameForegroundVisual
              : channelNameSaatKegiatan,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          fullScreenIntent: true,
          autoCancel: true,
          playSound: !silentForegroundBanner,
          sound: silentForegroundBanner
              ? null
              : RawResourceAndroidNotificationSound(rawSound),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          enableVibration: true,
          vibrationPattern: _alarmVibrationPattern,
          icon: '@drawable/ic_alarm_notif',
          color: const Color(0xFF1B3167),
          actions: const [
            AndroidNotificationAction(
              actionStopAlarm,
              'Matikan Alarm',
              cancelNotification: true,
              showsUserInterface: false,
            ),
          ],
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: !silentForegroundBanner,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      );
    }

    // Mode pengingat biasa (24 Jam / 12 Jam) dengan suara chime unik
    return NotificationDetails(
      android: AndroidNotificationDetails(
        silentForegroundBanner
            ? channelIdForegroundVisual
            : channelIdForStatus(status),
        silentForegroundBanner
            ? channelNameForegroundVisual
            : channelNameForStatus(status),
        importance: Importance.max,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
        playSound: !silentForegroundBanner,
        sound: silentForegroundBanner
            ? null
            : RawResourceAndroidNotificationSound(rawSound),
        audioAttributesUsage: AudioAttributesUsage.notification,
        enableVibration: true,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: !silentForegroundBanner,
      ),
    );
  }

  /// Inisialisasi local notification, alarm channels, timezone & background scheduler
  static Future<void> init() async {
    _ensureTimezoneInitialized();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _flnp.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Saat user mengetuk notifikasi atau tombol "Matikan Alarm", hentikan alarm
        stopAlarm(notificationId: response.id);
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    _initialized = true;

    // Bersihkan kartu preview lama jika masih tersisa di panel notifikasi
    if (!kIsWeb) {
      try {
        await _flnp.cancel(_legacyUpcomingAlarmNotificationId);
      } catch (_) {}
    }

    final androidImpl = _flnp.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    try {
      await androidImpl?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('⚠️ [NotificationService] requestNotificationsPermission: $e');
    }

    // Daftarkan 3 channel notifikasi (2 pengingat chime + 1 channel ALARM penuh) + 1 visual foreground
    final channels = [
      const AndroidNotificationChannel(
        channelId24Jam,
        channelName24Jam,
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(soundRaw24Jam),
        audioAttributesUsage: AudioAttributesUsage.notification,
        enableVibration: true,
        description: 'Pengingat 24 jam sebelum kegiatan Retali',
      ),
      const AndroidNotificationChannel(
        channelId12Jam,
        channelName12Jam,
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(soundRaw12Jam),
        audioAttributesUsage: AudioAttributesUsage.notification,
        enableVibration: true,
        description: 'Pengingat 12 jam sebelum kegiatan Retali',
      ),
      AndroidNotificationChannel(
        channelIdSaatKegiatan,
        channelNameSaatKegiatan,
        importance: Importance.max,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound(soundRawSaatKegiatan),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        vibrationPattern: _alarmVibrationPattern,
        description: 'Alarm mendesak saat kegiatan harus dilaksanakan',
      ),
      const AndroidNotificationChannel(
        channelIdForegroundVisual,
        channelNameForegroundVisual,
        importance: Importance.max,
        playSound: false,
        enableVibration: true,
        description: 'Banner notifikasi saat aplikasi sedang dibuka',
      ),
    ];

    for (final ch in channels) {
      await androidImpl?.createNotificationChannel(ch);
    }

    // Jalankan pengecekan & penjadwalan alarm OS pertama kali
    await checkAndTriggerPendingNotifications();

    // Timer berkala tiap 10 detik agar begitu waktunya tiba / notif baru masuk langsung berbunyi
    _checkScheduleTimer?.cancel();
    _checkScheduleTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      checkAndTriggerPendingNotifications();
    });

    // Otomatis pasang realtime listener jika Supabase client sudah siap
    setupSupabaseRealtime();
  }

  /// Menampilkan notifikasi popup lokal (mode Alarm penuh untuk Merah, chime untuk 24J/12J)
  static Future<int> showNotification({
    required String title,
    required String body,
    NotificationStatus status = NotificationStatus.hijau,
    String? payload,
    bool playInAppAudio = true,
  }) async {
    _notifCounter = (_notifCounter + 1) % 10000;
    final id = ((DateTime.now().millisecondsSinceEpoch ~/ 1000) + _notifCounter) &
        0x7fffffff;

    final inForeground = _isAppInForeground;
    final useSilentBanner = inForeground && !kIsWeb;

    final notificationDetails = _buildNotificationDetails(
      status: status,
      silentForegroundBanner: useSilentBanner,
    );

    if (!kIsWeb && _initialized) {
      try {
        await _flnp.show(id, title, body, notificationDetails, payload: payload);
      } catch (e) {
        debugPrint('⚠️ [NotificationService] Gagal menampilkan notifikasi lokal: $e');
      }
    }

    if (playInAppAudio && (inForeground || kIsWeb)) {
      if (isAlarmStatus(status)) {
        await playAlarmOnce();
      } else {
        await playNotificationSound(status);
      }
    }

    return id;
  }

  /// Menjadwalkan semua pengingat mendatang di AlarmManager OS Android
  /// agar tetap nongol & berbunyi tepat waktu meski APK ditutup atau sedang buka aplikasi lain:
  /// - H-24 jam: notifikasi pengingat biasa (notif_24jam.wav)
  /// - H-12 jam: notifikasi pengingat biasa (notif_12jam.wav)
  /// - Saat kegiatan (startDate): MODE ALARM PENUH (dering berulang + tembus lock screen)
  static Future<void> scheduleUpcomingNotifications(
    List<NotificationItem> items,
  ) async {
    _ensureTimezoneInitialized();

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final minScheduleTime = now.add(const Duration(seconds: 5));
    final activeScheduledIds = <int>{};

    AndroidScheduleMode scheduleMode = AndroidScheduleMode.alarmClock;
    if (!kIsWeb && _initialized && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final androidImpl = _flnp.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final canExact = await androidImpl?.canScheduleExactNotifications();
        if (canExact == false) {
          scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
        }
      } catch (_) {}
    }

    Future<void> scheduleOne({
      required NotificationItem item,
      required NotificationStatus status,
      required DateTime fireAt,
      required String title,
      required String body,
    }) async {
      if (!fireAt.isAfter(minScheduleTime)) return;

      final id = scheduledNotificationId(item.id, status);
      activeScheduledIds.add(id);

      if (onScheduleOverride != null) {
        await onScheduleOverride!(id, fireAt, status, title);
        return;
      }

      if (kIsWeb || !_initialized) return;

      final tzFireAt = tz.TZDateTime.from(fireAt.toUtc(), tz.UTC);
      final details = _buildNotificationDetails(
        status: status,
        silentForegroundBanner: false,
      );

      final effectiveMode = isAlarmStatus(status)
          ? scheduleMode
          : (scheduleMode == AndroidScheduleMode.alarmClock
              ? AndroidScheduleMode.exactAllowWhileIdle
              : scheduleMode);

      try {
        await _flnp.zonedSchedule(
          id,
          title,
          body,
          tzFireAt,
          details,
          androidScheduleMode: effectiveMode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: item.id,
        );
      } catch (e) {
        // Fallback aman ke inexactAllowWhileIdle jika exact alarm ditolak OS
        try {
          await _flnp.zonedSchedule(
            id,
            title,
            body,
            tzFireAt,
            details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: item.id,
          );
        } catch (fallbackErr) {
          debugPrint(
            '⚠️ [NotificationService] Gagal menjadwalkan notif (${item.id}/${status.name}): $fallbackErr',
          );
        }
      }
    }

    for (final item in items) {
      final start = item.startDate;
      if (start == null) continue;

      final cleanTitle =
          item.title.trim().isNotEmpty ? item.title.trim() : 'kegiatan';

      // 1. H-24 Jam (Hijau - pengingat biasa)
      await scheduleOne(
        item: item,
        status: NotificationStatus.hijau,
        fireAt: start.subtract(const Duration(hours: 24)),
        title: 'Peringatan 24 Jam: $cleanTitle',
        body: '24 jam lagi $cleanTitle harus dilaksanakan',
      );

      // 2. H-12 Jam (Kuning - pengingat biasa)
      await scheduleOne(
        item: item,
        status: NotificationStatus.kuning,
        fireAt: start.subtract(const Duration(hours: 12)),
        title: 'Peringatan 12 Jam: $cleanTitle',
        body: '12 jam lagi $cleanTitle harus dilaksanakan',
      );

      // 3. Harus Dikerjakan (Merah - mode alarm bunyi 1x)
      await scheduleOne(
        item: item,
        status: NotificationStatus.merah,
        fireAt: start,
        title: 'Harus Dikerjakan: $cleanTitle',
        body: 'Saat ini jadwal $cleanTitle harus dilaksanakan!',
      );
    }

    // Batalkan jadwal lama yang sudah tidak ada di daftar notifikasi
    final previousRaw = prefs.getStringList(_scheduledIdsPrefKey) ?? [];
    for (final raw in previousRaw) {
      final prevId = int.tryParse(raw);
      if (prevId != null && !activeScheduledIds.contains(prevId)) {
        if (!kIsWeb && _initialized) {
          try {
            await _flnp.cancel(prevId);
          } catch (_) {}
        }
      }
    }

    await prefs.setStringList(
      _scheduledIdsPrefKey,
      activeScheduledIds.map((e) => e.toString()).toList(),
    );
  }

  static int _urgencyRank(NotificationStatus status) {
    switch (status) {
      case NotificationStatus.merah:
        return 3;
      case NotificationStatus.kuning:
        return 2;
      case NotificationStatus.hijau:
        return 1;
      case NotificationStatus.abuAbu:
        return 0;
    }
  }

  /// Memeriksa status notifikasi yang ditujukan untuk user yang sedang login,
  /// menjadwalkan alarm OS untuk waktu mendatang, dan memunculkan pop-up + suara
  /// saat sudah masuk waktunya:
  /// - Hijau (24 Jam sebelum): chime lembut 1x
  /// - Kuning (12 Jam sebelum): chime cerah 1x
  /// - Merah (Saat harus dikerjakan): MODE ALARM PENUH (dering berulang + popup Matikan Alarm)
  /// - Abu-Abu (> 24 Jam): dijadwalkan di AlarmManager OS untuk nanti
  static Future<void> checkAndTriggerPendingNotifications({
    List<NotificationItem>? items,
  }) async {
    if (_isChecking) return;
    _isChecking = true;

    try {
      final list = items ?? await ApiService.getNotificationItems();
      if (list.isEmpty) return;

      // 1. Selalu jadwalkan pengingat/alarm mendatang di AlarmManager OS Android
      //    agar tetap berbunyi tepat waktu walau aplikasi ditutup atau buka aplikasi lain.
      await scheduleUpcomingNotifications(list);

      // 2. Picu notifikasi yang saat ini sudah memasuki waktunya
      final prefs = await SharedPreferences.getInstance();
      NotificationStatus? highestTriggeredStatus;
      bool triggeredAny = false;

      for (final item in list) {
        final title = item.title.trim().isNotEmpty ? item.title.trim() : 'kegiatan';

        switch (item.status) {
          case NotificationStatus.hijau:
            final key = 'notif_alert_${item.id}_hijau';
            final alreadySent = prefs.getBool(key) ?? false;
            if (!alreadySent) {
              await prefs.setBool(key, true);
              await showNotification(
                title: 'Peringatan 24 Jam: $title',
                body: '24 jam lagi $title harus dilaksanakan',
                status: NotificationStatus.hijau,
                payload: item.id,
                playInAppAudio: false,
              );
              triggeredAny = true;
              if (highestTriggeredStatus == null ||
                  _urgencyRank(NotificationStatus.hijau) >
                      _urgencyRank(highestTriggeredStatus)) {
                highestTriggeredStatus = NotificationStatus.hijau;
              }
              debugPrint('🔔 [Triggered 24 Jam] Notifikasi hijau terkirim untuk: $title');
            }
            break;

          case NotificationStatus.kuning:
            final key = 'notif_alert_${item.id}_kuning';
            final alreadySent = prefs.getBool(key) ?? false;
            if (!alreadySent) {
              await prefs.setBool(key, true);
              await showNotification(
                title: 'Peringatan 12 Jam: $title',
                body: '12 jam lagi $title harus dilaksanakan',
                status: NotificationStatus.kuning,
                payload: item.id,
                playInAppAudio: false,
              );
              triggeredAny = true;
              if (highestTriggeredStatus == null ||
                  _urgencyRank(NotificationStatus.kuning) >
                      _urgencyRank(highestTriggeredStatus)) {
                highestTriggeredStatus = NotificationStatus.kuning;
              }
              debugPrint('🔔 [Triggered 12 Jam] Notifikasi kuning terkirim untuk: $title');
            }
            break;

          case NotificationStatus.merah:
            final key = 'notif_alert_${item.id}_merah';
            final alreadySent = prefs.getBool(key) ?? false;
            if (!alreadySent) {
              await prefs.setBool(key, true);
              await showNotification(
                title: 'Harus Dikerjakan: $title',
                body: 'Saat ini jadwal $title harus dilaksanakan!',
                status: NotificationStatus.merah,
                payload: item.id,
                playInAppAudio: false,
              );
              triggeredAny = true;
              highestTriggeredStatus = NotificationStatus.merah;
              debugPrint('⏰ [ALARM Triggered] Harus Dikerjakan: $title');
            }
            break;

          case NotificationStatus.abuAbu:
            // Abu-abu (> 24 jam): belum berbunyi sekarang, sudah dijadwalkan di AlarmManager OS
            break;
        }
      }

      if (triggeredAny) {
        if (highestTriggeredStatus == NotificationStatus.merah) {
          if (_isAppInForeground || kIsWeb) {
            await playAlarmOnce();
          }
        } else if (highestTriggeredStatus != null &&
            (_isAppInForeground || kIsWeb)) {
          await playNotificationSound(highestTriggeredStatus);
        }

        if (items == null) {
          notifyAppListeners();
        }
      }
    } catch (e) {
      debugPrint('⚠️ [checkAndTriggerPendingNotifications] Error: $e');
    } finally {
      _isChecking = false;
    }
  }

  /// Mengaktifkan Realtime listener notifikasi dari Supabase
  static void setupSupabaseRealtime({
    Function(Map<String, dynamic> payload)? onNewNotification,
  }) {
    final client = SupabaseService.client;
    if (client == null) {
      debugPrint('ℹ️ [NotificationService] Supabase belum aktif, listener realtime ditunda.');
      return;
    }

    try {
      _supabaseRealtimeChannel?.unsubscribe();

      _supabaseRealtimeChannel = client
          .channel('public:notifications_realtime')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            callback: (payload) async {
              debugPrint('🔔 [Supabase Realtime Notifications] Event: ${payload.eventType}');
              await checkAndTriggerPendingNotifications();
              notifyAppListeners();
              if (payload.newRecord.isNotEmpty) {
                onNewNotification?.call(payload.newRecord);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notification_recipients',
            callback: (payload) async {
              debugPrint('🔔 [Supabase Realtime Recipients] Event: ${payload.eventType}');
              await checkAndTriggerPendingNotifications();
              notifyAppListeners();
              if (payload.newRecord.isNotEmpty) {
                onNewNotification?.call(payload.newRecord);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'itineraries',
            callback: (payload) async {
              debugPrint('🔔 [Supabase Realtime Itineraries] Event: ${payload.eventType}');
              await checkAndTriggerPendingNotifications();
              notifyAppListeners();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'itinerary_days',
            callback: (payload) async {
              debugPrint('🔔 [Supabase Realtime ItineraryDays] Event: ${payload.eventType}');
              await checkAndTriggerPendingNotifications();
              notifyAppListeners();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'itinerary_activities',
            callback: (payload) async {
              debugPrint('🔔 [Supabase Realtime ItineraryActivities] Event: ${payload.eventType}');
              await checkAndTriggerPendingNotifications();
              notifyAppListeners();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'checklist_assignments',
            callback: (payload) async {
              debugPrint('🔔 [Supabase Realtime ChecklistAssignments] Event: ${payload.eventType}');
              await checkAndTriggerPendingNotifications();
              notifyAppListeners();
            },
          )
          .subscribe();

      debugPrint('✅ [NotificationService] Realtime notifications channel tersambung.');
    } catch (e) {
      debugPrint('⚠️ [NotificationService] Error realtime Supabase: $e');
    }
  }

  /// Hentikan realtime listener, timer, dan audio player
  static void dispose() {
    _supabaseRealtimeChannel?.unsubscribe();
    _supabaseRealtimeChannel = null;
    _checkScheduleTimer?.cancel();
    _checkScheduleTimer = null;
    _soundPlayer?.dispose();
    _soundPlayer = null;
    _listeners.clear();
  }
}
