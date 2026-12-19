# Screenshots harness

`screenshots_test.dart` renders the real app UI (splash, onboarding, home,
search, PDF/video/image studios, library, AI assistant, developer,
settings) at 360×800 logical points, DPR 3 (1080×2400 PNG), with the
bundled Tajawal font loaded.

It lives outside `test/` so CI's `flutter test` never runs it.

```bash
python3 tool/fetch_font.py   # font must exist locally
FLUTTER_ROOT=/path/to/flutter \
SCREENSHOT_DIR=/path/to/output \
flutter test tool/screenshots/screenshots_test.dart
```

`FLUTTER_ROOT` is used to load MaterialIcons from the Flutter cache.
If Noto Color Emoji / Noto Sans Math are installed on the machine, they
are registered as fallback fonts (real Android devices ship them).
