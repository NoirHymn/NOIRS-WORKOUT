import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

const Color kCanvas = Color(0xFF0B0B0D);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initNotifications();
  } catch (_) {}
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: kCanvas,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: kCanvas,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const WorkoutApp());
}

class WorkoutApp extends StatelessWidget {
  const WorkoutApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: "Noir's Fitness",
      debugShowCheckedModeBanner: false,
      home: WorkoutPage(),
    );
  }
}

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key});

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(kCanvas)
      // The page calls Haptic.postMessage() for light taps.
      ..addJavaScriptChannel(
        'Haptic',
        onMessageReceived: (_) => HapticFeedback.lightImpact(),
      )
      // The page calls Pick.postMessage() to choose the Hevy CSV file.
      ..addJavaScriptChannel('Pick', onMessageReceived: (_) => _pickCsv())
      // The page sends the notification settings as JSON on every change.
      ..addJavaScriptChannel('Notif',
          onMessageReceived: (m) => scheduleNotifications(m.message));
    _loadPage();
  }

  Future<void> _pickCsv() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    if (res == null) return;
    final f = res.files.single;
    final bytes = f.bytes ?? await File(f.path!).readAsBytes();
    final text = utf8.decode(bytes, allowMalformed: true);
    await _controller.runJavaScript('window.onCsv(${jsonEncode(text)})');
  }

  Future<void> _loadPage() async {
    final html = await rootBundle.loadString('assets/index.html');
    // A real https base URL gives the page a normal origin, so localStorage
    // (the "done" checkmarks and the sound setting) is kept between launches.
    await _controller.loadHtmlString(html, baseUrl: 'https://workout.app/');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kCanvas,
      body: SafeArea(child: WebViewWidget(controller: _controller)),
    );
  }
}

// ---------------- Notifications ----------------
final FlutterLocalNotificationsPlugin _np = FlutterLocalNotificationsPlugin();
Future<void> _chain = Future.value();

Future<void> initNotifications() async {
  tzdata.initializeTimeZones();
  try {
    tz.setLocalLocation(
        tz.getLocation(await FlutterTimezone.getLocalTimezone()));
  } catch (_) {}
  await _np.initialize(const InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  ));
}

void scheduleNotifications(String json) {
  _chain = _chain.then((_) => _apply(json)).catchError((_) {});
}

Future<void> _sched(int id, String title, String body, tz.TZDateTime t,
    String channel, String channelName) async {
  final details = NotificationDetails(
    android: AndroidNotificationDetails(channel, channelName,
        importance: Importance.high, priority: Priority.high),
  );
  for (final mode in [
    AndroidScheduleMode.exactAllowWhileIdle,
    AndroidScheduleMode.inexactAllowWhileIdle
  ]) {
    try {
      await _np.zonedSchedule(id, title, body, t, details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
      return;
    } catch (_) {}
  }
}

Future<void> _apply(String json) async {
  final c = jsonDecode(json) as Map<String, dynamic>;
  final w = c['water'] as Map<String, dynamic>;
  final k = c['wk'] as Map<String, dynamic>;
  await _np.cancelAll();
  if (w['on'] != true && k['on'] != true) return;
  await _np
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  final now = tz.TZDateTime.now(tz.local);
  int mins(String s) {
    final p = s.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  if (w['on'] == true) {
    final n = (w['n'] as num).toInt();
    final cups = (c['cups'] as num?)?.toInt() ?? 0;
    final s = mins(w['start'] as String);
    var e = mins(w['end'] as String);
    if (e <= s) e += 1440;
    for (var d = 0; d < 7; d++) {
      for (var i = 0; i < n; i++) {
        if (d == 0 && i < cups) continue;
        final m = n == 1
            ? s
            : (i == n - 1 ? e : s + (((e - s) * i / (n - 1)) / 5).round() * 5);
        final t =
            tz.TZDateTime(tz.local, now.year, now.month, now.day + d, m ~/ 60, m % 60);
        if (t.isBefore(now)) continue;
        await _sched(1000 + d * 100 + i, 'وقت الماي 💧', 'كباية ${i + 1} من $n',
            t, 'water', 'تذكير الماي');
      }
    }
  }
  if (k['on'] == true) {
    final days = (k['days'] as List).map((x) => (x as num).toInt()).toList();
    final tm = mins(k['time'] as String);
    for (var d = 0; d < 7; d++) {
      if (d == 0 && c['trained'] == true) continue;
      final day = DateTime(now.year, now.month, now.day + d);
      if (!days.contains(day.weekday)) continue;
      final t = tz.TZDateTime(
          tz.local, day.year, day.month, day.day, tm ~/ 60, tm % 60);
      if (t.isBefore(now)) continue;
      await _sched(5000 + d, 'وقت التمرين 💪', 'جدول اليوم جاهز، يلا نبلّش', t,
          'workout', 'تذكير التمرين');
    }
  }
}
