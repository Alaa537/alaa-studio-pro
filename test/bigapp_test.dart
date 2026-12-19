import 'dart:convert';

import 'package:alaa_studio_pro/app/theme.dart';
import 'package:alaa_studio_pro/features/bigapp/adaptive_layout.dart';
import 'package:alaa_studio_pro/features/bigapp/cleanup_models.dart';
import 'package:alaa_studio_pro/features/bigapp/collections_models.dart';
import 'package:alaa_studio_pro/features/bigapp/drafts_models.dart';
import 'package:alaa_studio_pro/features/bigapp/shortcut_target.dart';
import 'package:alaa_studio_pro/features/bigapp/stats_models.dart';
import 'package:alaa_studio_pro/features/bigapp/whats_new.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('shortcut extras -> target', () {
    test('the four static shortcuts resolve', () {
      expect(
        parseShortcutExtras({
          kShortcutActionExtra: 'scan_document',
          kShortcutToolIdExtra: 'pdf_scan',
        }),
        const ShortcutTarget(
          action: ShortcutAction.scanDocument,
          toolId: 'pdf_scan',
        ),
      );
      expect(parseShortcutValue('compress_video')?.toolId, 'vid_compress');
      expect(parseShortcutValue('open_pdf')?.pickKind, 'pdf');
      final play = parseShortcutExtras({
        kShortcutActionExtra: 'play_video',
        kShortcutToolIdExtra: '',
      });
      expect(play?.action, ShortcutAction.playVideo);
      expect(play?.toolId, isNull);
      expect(play?.pickKind, 'video');
    });
    test('tool id alone infers the action; explicit tool wins', () {
      expect(
        parseShortcutExtras({'toolId': 'vid_compress'})?.action,
        ShortcutAction.compressVideo,
      );
      expect(
        parseShortcutExtras({
          'action': 'scan',
          'toolId': 'doc_scanner_v2',
        })?.toolId,
        'doc_scanner_v2',
      );
    });
    test('unknown or empty extras are ignored', () {
      expect(parseShortcutExtras(const {}), isNull);
      expect(parseShortcutValue('settings'), isNull);
      expect(parseShortcutValue(null), isNull);
    });
  });
  group('statistics', () {
    test('saved/grown/percent/top tool', () {
      final summary = summarizeStats([
        const StatEvent(
          kind: 'video',
          toolId: 'vid_compress',
          inputBytes: 1000,
          outputBytes: 400,
          atMs: 10,
          path: '/a.mp4',
        ),
        const StatEvent(
          kind: 'video',
          toolId: 'vid_compress',
          inputBytes: 500,
          outputBytes: 500,
          atMs: 20,
          path: '/b.mp4',
        ),
        const StatEvent(
          kind: 'pdf',
          toolId: 'pdf_merge',
          inputBytes: 100,
          outputBytes: 250,
          atMs: 30,
          path: '/c.pdf',
        ),
        const StatEvent(kind: 'image', outputBytes: 50, atMs: 40),
      ]);
      expect(summary.fileCount, 4);
      expect(summary.savedBytes, 600);
      expect(summary.grownBytes, 150);
      expect(summary.netSavedBytes, 450);
      expect(summary.knownInputBytes, 1600);
      expect(summary.savingsPercent, closeTo(28.125, 0.001));
      expect(summary.topToolId, 'vid_compress');
      expect(summary.topToolCount, 2);
      expect(summary.byKind['video'], 2);
      expect(summary.lastAtMs, 40);
    });
    test('library fallback de-duplicates by path', () {
      final summary = summarizeStats(
        [
          const StatEvent(
            kind: 'pdf',
            outputBytes: 10,
            atMs: 1,
            path: '/x.pdf',
          ),
        ],
        fallback: [
          const StatEvent(
            kind: 'pdf',
            outputBytes: 10,
            atMs: 1,
            path: '/x.pdf',
          ),
          const StatEvent(
            kind: 'pdf',
            outputBytes: 20,
            atMs: 2,
            path: '/y.pdf',
          ),
        ],
      );
      expect(summary.fileCount, 2);
      expect(summary.totalOutputBytes, 30);
    });
    test('old OutputRecord JSON (no tool/inputSize) still reads', () {
      final old = {
        'path': '/old.pdf',
        'name': 'old.pdf',
        'kind': 'pdf',
        'size': 123,
        'at': 5,
      };
      final event = StatEvent.fromRecordJson(old)!;
      expect(event.toolId, isNull);
      expect(event.inputBytes, isNull);
      expect(event.savedBytes, 0);
      final merged = const OutputStatsFields(
        toolId: 'pdf_compress',
        inputBytes: 999,
      ).mergeInto(old);
      expect(merged['tool'], 'pdf_compress');
      expect(merged['inputSize'], 999);
      expect(merged['name'], 'old.pdf');
      expect(OutputStatsFields.fromRecordJson(merged).inputBytes, 999);
      // Empty fields write nothing (v4 shape preserved).
      expect(const OutputStatsFields().mergeInto(old), old);
    });
  });
  group('batch rename', () {
    test('pattern + number keeps extension', () {
      final plans = planBatchRename(
        paths: ['/v/a.mp4', '/v/b.mp4', '/v/c.mkv'],
        pattern: 'حلقة {n}',
        start: 3,
        padding: 2,
      );
      expect(plans.map((p) => p.newName), [
        'حلقة 03.mp4',
        'حلقة 04.mp4',
        'حلقة 05.mkv',
      ]);
      expect(plans.first.newPath, '/v/حلقة 03.mp4');
    });
    test('no {n} appends number; {name} and {ext} work', () {
      final plans = planBatchRename(
        paths: ['/x/photo.jpg'],
        pattern: '{name} معدل{ext}',
      );
      expect(plans.single.newName, 'photo معدل 1.jpg');
    });
    test('collisions get a suffix, illegal chars sanitized', () {
      final plans = planBatchRename(
        paths: ['/x/a.pdf', '/x/b.pdf'],
        pattern: 'تقرير/نهائي {n}',
        existingNames: {'تقرير_نهائي 1.pdf'},
      );
      expect(plans[0].newName, 'تقرير_نهائي 1 (2).pdf');
      expect(plans[1].newName, 'تقرير_نهائي 2.pdf');
    });
  });
  group('smart cleanup suggestions', () {
    const day = 24 * 60 * 60 * 1000;
    final now = 100 * day;
    test('old output/draft/temp suggested, fresh and protected not', () {
      final suggestions = buildCleanupSuggestions(
        nowMs: now,
        outputs: [
          (path: '/old.pdf', name: 'old.pdf', sizeBytes: 100, createdAtMs: now - 40 * day),
          (path: '/new.pdf', name: 'new.pdf', sizeBytes: 100, createdAtMs: now - 2 * day),
          (path: '/fav.pdf', name: 'fav.pdf', sizeBytes: 100, createdAtMs: now - 90 * day),
        ],
        drafts: [
          (storageKey: 'annot_draft_a', title: 'a', sizeBytes: 10, updatedAtMs: now - 20 * day, isFile: false),
          (storageKey: 'annot_draft_b', title: 'b', sizeBytes: 10, updatedAtMs: null, isFile: false),
        ],
        tempFiles: [
          (path: '/tmp/thumb.png', sizeBytes: 50, modifiedAtMs: now - 2 * day),
          (path: '/tmp/fresh.png', sizeBytes: 50, modifiedAtMs: now - 1000),
        ],
        protectedPaths: {'/fav.pdf'},
      );
      expect(suggestions.totalCount, 3);
      expect(suggestions.totalBytes, 160);
      final kinds = suggestions.groups.map((g) => g.kind).toSet();
      expect(kinds, {
        CleanupKind.oldOutput,
        CleanupKind.oldDraft,
        CleanupKind.tempCache,
      });
      // Unknown-date draft is never suggested; outputs not preselected.
      expect(
        suggestions.all.any((c) => c.prefsKey == 'annot_draft_b'),
        isFalse,
      );
      expect(CleanupKind.oldOutput.preselected, isFalse);
      expect(CleanupKind.tempCache.preselected, isTrue);
    });

    test('exactly 30 days is not old enough', () {
      final suggestions = buildCleanupSuggestions(
        nowMs: now,
        outputs: [
          (path: '/a.pdf', name: 'a.pdf', sizeBytes: 1, createdAtMs: now - 30 * day),
        ],
        drafts: const [],
        tempFiles: const [],
      );
      expect(suggestions.isEmpty, isTrue);
    });
  });

  group('accent + theme-mode compatibility', () {
    test('six accents, first four unchanged from v4', () {
      expect(kAccentThemes.length, 6);
      expect(kAccentThemes[0].name, 'بنفسجي ملكي');
      expect(kAccentThemes[1].name, 'ذهبي فخم');
      expect(kAccentThemes[2].name, 'زمردي');
      expect(kAccentThemes[3].name, 'وردي ليلي');
      expect(kAccentThemes[0].colors.first, const Color(0xFF7C4DFF));
      expect(accentAt(2).name, 'زمردي');
      expect(accentAt(99), kAccentThemes.last);
      expect(accentAt(-5), kAccentThemes.first);
      expect(normalizeAccentIndex(4), 4);
    });

    test('theme mode indices keep v4 meaning, AMOLED is 3', () {
      expect(AppThemeModeX.fromIndex(0), AppThemeMode.dark);
      expect(AppThemeModeX.fromIndex(1), AppThemeMode.light);
      expect(AppThemeModeX.fromIndex(2), AppThemeMode.system);
      expect(AppThemeModeX.fromIndex(3), AppThemeMode.amoled);
      expect(AppThemeModeX.fromIndex(99), AppThemeMode.dark);
      expect(AppThemeModeX.fromIndex(null), AppThemeMode.dark);
    });

    test('AMOLED palette is true black and builds a black theme', () {
      expect(AppPalette.amoled.bg, const Color(0xFF000000));
      expect(AppPalette.amoled.bg2, const Color(0xFF000000));
      expect(AppPalette.amoled.isAmoled, isTrue);
      final theme = buildAppThemeForMode(
        0,
        AppThemeMode.amoled,
        Brightness.light,
      );
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(theme.brightness, Brightness.dark);
      expect(
        AppThemeMode.system.paletteFor(Brightness.light),
        AppPalette.light,
      );
    });
  });

  group('draft parsers', () {
    test('annotation draft counts items/pages, unknown source honest', () {
      final raw = jsonEncode({
        'v': 1,
        'items': [
          {'id': '1', 'kind': 'stroke', 'page': 0, 'points': [[0, 0]], 'color': 1},
          {'id': '2', 'kind': 'text', 'page': 2, 'points': [[0, 0]], 'color': 1, 'text': 'ملحوظة'},
        ],
      });
      final draft = parseAnnotationDraft('annot_draft_abcd1234', raw)!;
      expect(draft.itemCount, 2);
      expect(draft.detail, contains('2 تعليق على 2 صفحة'));
      expect(draft.sourcePath, isNull);
      expect(draft.updatedAtMs, isNull);
      expect(parseAnnotationDraft('k', '{"v":1,"items":[]}'), isNull);
      expect(parseAnnotationDraft('k', 'not json'), isNull);
    });

    test('generic video/scanner draft fields are tolerant', () {
      final draft = parseGenericDraft(
        'video_draft_1',
        jsonEncode({
          'name': 'مشروعي',
          'path': '/v/in.mp4',
          'clips': [1, 2, 3],
          'updatedAt': 1700000000, // seconds
        }),
        kind: DraftKind.videoEdit,
      )!;
      expect(draft.title, 'مشروعي');
      expect(draft.sourcePath, '/v/in.mp4');
      expect(draft.itemCount, 3);
      expect(draft.updatedAtMs, 1700000000000);
      expect(draftKindForPrefsKey('scan_draft_x'), DraftKind.scanner);
      expect(draftKindForPrefsKey('annot_draft_x'), DraftKind.pdfAnnotations);
      expect(draftKindForPrefsKey('accent'), isNull);
    });
  });

  group('collections', () {
    test('assign/filter/favorite/rename paths + round-trip', () {
      var state = CollectionsState.empty.addCollection(
        const LibraryCollection(
          id: 'c1',
          name: 'شغل',
          colorArgb: 0xFF7C4DFF,
          createdAtMs: 1,
        ),
      );
      state = state.assign(['/a.pdf', '/b.pdf'], ['c1']);
      state = state.toggleFavorite('/a.pdf');
      state = state.setTags('/b.pdf', ['مهم', 'مهم', ' ']);
      expect(const CollectionFilter.collection('c1').matches(state, '/a.pdf'), isTrue);
      expect(const CollectionFilter.favorites().matches(state, '/b.pdf'), isFalse);
      expect(const CollectionFilter.tag('مهم').matches(state, '/b.pdf'), isTrue);
      expect(state.countIn('c1'), 2);

      state = state.renamePaths({'/a.pdf': '/a2.pdf'});
      expect(state.favoritePaths, {'/a2.pdf'});
      expect(state.assignments.keys, contains('/a2.pdf'));

      final restored = CollectionsState.decode(state.encode());
      expect(restored.collections.single.name, 'شغل');
      expect(restored.favoritePaths, {'/a2.pdf'});
      expect(CollectionsState.decode('garbage').collections, isEmpty);

      state = state.deleteCollection('c1');
      expect(state.collections, isEmpty);
      expect(state.assignments, isEmpty);
      expect(state.favoritePaths, {'/a2.pdf'}); // files untouched
    });
  });

  group('whats new gate', () {
    test('version comparison', () {
      expect(compareVersions('5.0.0', '4.1.0+5'), greaterThan(0));
      expect(compareVersions('v5.0', '5.0.0'), 0);
      expect(compareVersions('4.1.0', '5.0.0'), lessThan(0));
    });

    test('shown once after update, never on fresh install', () {
      expect(
        shouldShowWhatsNew(
          savedVersion: '4.1.0',
          currentVersion: '5.0.0',
          onboardingDone: true,
        ),
        isTrue,
      );
      expect(
        shouldShowWhatsNew(
          savedVersion: '5.0.0',
          currentVersion: '5.0.0',
          onboardingDone: true,
        ),
        isFalse,
      );
      expect(
        shouldShowWhatsNew(
          savedVersion: null,
          currentVersion: '5.0.0',
          onboardingDone: false,
        ),
        isFalse,
      );
      expect(
        shouldShowWhatsNew(
          savedVersion: null,
          currentVersion: '5.0.0',
          onboardingDone: true,
        ),
        isTrue,
      );
    });
  });

  test('adaptive grid columns', () {
    expect(adaptiveGridColumns(360), 2);
    expect(adaptiveGridColumns(700), 3);
    expect(adaptiveGridColumns(1000), 4);
    expect(adaptiveGridColumns(1400), 5);
    expect(isTwoPaneWidth(840), isTrue);
    expect(isTwoPaneWidth(600), isFalse);
  });
}
