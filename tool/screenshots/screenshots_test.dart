// ignore_for_file: invalid_use_of_visible_for_testing_member
// (this file IS a test harness, it just lives outside test/)
//
// Renders real screenshots of the actual app UI (golden-style harness).
//
// This lives OUTSIDE test/ on purpose so CI's `flutter test` never runs
// it. Run it manually:
//
//   FLUTTER_ROOT=/path/to/flutter \
//   SCREENSHOT_DIR=/path/to/output \
//   flutter test tool/screenshots/screenshots_test.dart
//
// Screens are rendered at 360x800 logical points with DPR 3
// (1080x2400 px) with the bundled Tajawal font and Material icons loaded,
// so the PNGs look like the real app on a phone.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:alaa_studio_pro/app/shell.dart';
import 'package:alaa_studio_pro/app/theme.dart';
import 'package:alaa_studio_pro/core/app_state.dart';
import 'package:alaa_studio_pro/features/library/library_screen.dart';
import 'package:alaa_studio_pro/features/onboarding/onboarding_screen.dart';
import 'package:alaa_studio_pro/features/onboarding/splash_screen.dart';
import 'package:alaa_studio_pro/features/settings/settings_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _shotKey = GlobalKey();
late final String _outDir;

Future<void> _loadFonts() async {
  final tajawal = FontLoader('Tajawal');
  for (final name in [
    'Tajawal-Regular.ttf',
    'Tajawal-Medium.ttf',
    'Tajawal-Bold.ttf',
    'Tajawal-ExtraBold.ttf',
  ]) {
    tajawal.addFont(rootBundle.load('assets/fonts/$name'));
  }
  await tajawal.load();
  for (final (family, path) in [
    ('Noto Color Emoji', '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'),
    (
      'Noto Sans Math',
      '/usr/share/fonts/truetype/noto/NotoSansMath-Regular.ttf',
    ),
  ]) {
    final f = File(path);
    if (await f.exists()) {
      final bytes = await f.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final iconsFile = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/'
      'MaterialIcons-Regular.otf',
    );
    if (await iconsFile.exists()) {
      final bytes = await iconsFile.readAsBytes();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
}

Future<void> _seedState() async {
  SharedPreferences.setMockInitialValues({
    'onboardingDone': true,
    'favorites': ['vid_trim', 'pdf_merge', 'img_collage'],
    'recentTools': ['vid_audio', 'pdf_watermark', 'img_filters'],
  });
  await AppState.instance.load();

  // Sample outputs so Home/Library look alive.
  final tmp = await Directory.systemTemp.createTemp('alaa_shots');
  final sample = img.Image(width: 480, height: 360);
  for (var y = 0; y < sample.height; y++) {
    for (var x = 0; x < sample.width; x++) {
      sample.setPixelRgb(
        x,
        y,
        (x / sample.width * 200 + 40).round(),
        (y / sample.height * 160 + 60).round(),
        220,
      );
    }
  }
  final imageFile = File('${tmp.path}/collage_20261219.png')
    ..writeAsBytesSync(img.encodePng(sample));
  final pdfFile = File('${tmp.path}/pdf_merged_20261219.pdf')
    ..writeAsBytesSync(List.filled(482000, 0));
  final videoFile = File('${tmp.path}/video_trimmed_20261219.mp4')
    ..writeAsBytesSync(List.filled(5240000, 0));
  final now = DateTime.now().millisecondsSinceEpoch;
  AppState.instance.outputs.value = [
    OutputRecord(
      path: imageFile.path,
      name: 'collage_20261219.png',
      kind: 'image',
      sizeBytes: await imageFile.length(),
      createdAtMs: now - 3600000,
    ),
    OutputRecord(
      path: pdfFile.path,
      name: 'pdf_merged_20261219.pdf',
      kind: 'pdf',
      sizeBytes: await pdfFile.length(),
      createdAtMs: now - 7200000,
    ),
    OutputRecord(
      path: videoFile.path,
      name: 'video_trimmed_20261219.mp4',
      kind: 'video',
      sizeBytes: await videoFile.length(),
      createdAtMs: now - 10800000,
    ),
  ];
}

Widget _wrap(Widget child) {
  return RepaintBoundary(
    key: _shotKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(0),
      builder: (context, c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    ),
  );
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 700));
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_shotKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$_outDir/$name')
        .writeAsBytes(data!.buffer.asUint8List(), flush: true);
  });
  // ignore: avoid_print
  print('screenshot: $name');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _outDir =
      Platform.environment['SCREENSHOT_DIR'] ??
      '${Directory.current.path}/build/screenshots';

  setUpAll(() async {
    await Directory(_outDir).create(recursive: true);
    await _loadFonts();
    await _seedState();
  });

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('splash + onboarding', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(_wrap(SplashScreen(onDone: () {})));
    await tester.pump(const Duration(milliseconds: 1500));
    await _shot(tester, '01-splash.png');

    await tester.pumpWidget(_wrap(OnboardingScreen(onDone: () {})));
    await tester.pump(const Duration(milliseconds: 800));
    await _shot(tester, '02-onboarding.png');
  });

  testWidgets('shell screens', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(_wrap(const AppShell()));
    await tester.pump(const Duration(milliseconds: 1200));
    await _shot(tester, '03-home.png');

    // Search
    await tester.enterText(find.byType(TextField).first, 'قص فيديو');
    await tester.pump(const Duration(milliseconds: 800));
    await _shot(tester, '04-search.png');
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump(const Duration(milliseconds: 500));

    // PDF studio
    await tester.tap(find.text('PDF').last);
    await tester.pump(const Duration(milliseconds: 1200));
    await _shot(tester, '05-pdf.png');

    // Video studio
    await tester.tap(find.text('فيديو').last);
    await tester.pump(const Duration(milliseconds: 1200));
    await _shot(tester, '06-video.png');

    // Image studio
    await tester.tap(find.text('صور').last);
    await tester.pump(const Duration(milliseconds: 1200));
    await _shot(tester, '07-image.png');

    // AI assistant open
    await tester.tap(find.byIcon(Icons.auto_awesome_rounded).first);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.enterText(find.byType(TextField).last, 'عاوز أقص فيديو');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pump(const Duration(milliseconds: 900));
    await _shot(tester, '09-assistant.png');
    // Let the auto-navigation timer fire so no timers leak.
    await tester.pump(const Duration(milliseconds: 1500));

    // Developer
    await tester.tap(find.text('المطور').last);
    await tester.pump(const Duration(milliseconds: 1200));
    await _shot(tester, '10-developer.png');
  });

  testWidgets('library + settings', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(_wrap(const LibraryScreen()));
    await tester.pump(const Duration(milliseconds: 1000));
    await _shot(tester, '08-library.png');

    await tester.pumpWidget(_wrap(const SettingsScreen()));
    await tester.pump(const Duration(milliseconds: 1000));
    await _shot(tester, '11-settings.png');
  });
}
