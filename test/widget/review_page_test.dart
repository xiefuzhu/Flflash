import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:drift/drift.dart' hide Column, isNotNull, isNull;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/app/l10n/app_ui_localizations.dart';
import 'package:mc00_flash/app/theme/theme_controller.dart';
import 'package:mc00_flash/app/window/window_header_shell.dart';
import 'package:mc00_flash/core/contracts/contracts.dart';
import 'package:mc00_flash/core/database/app_database.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/decks/deck_repository.dart';
import 'package:mc00_flash/features/review/review_home_section.dart';
import 'package:mc00_flash/features/review/review_page.dart';
import 'package:mc00_flash/features/review/review_repository.dart'
    hide kPrefDailyNewCardsPerDeck;
import 'package:mc00_flash/features/review/review_scheduler.dart';
import 'package:mc00_flash/features/review/review_settings_section.dart';
import 'package:mc00_flash/ui/prism.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/support.dart';

/// Delegating [ReviewRepository] wrapper that optionally pauses `submitRating`
/// on a [Completer] to deterministically verify the `isSubmitting` UI lock.
class _ControllableReviewRepository implements ReviewRepository {
  _ControllableReviewRepository(this._inner);

  final ReviewRepository _inner;
  Completer<void>? submitGate;
  Completer<void>? revealGate;
  int submitCallCount = 0;

  @override
  Future<ReviewSessionSnapshot> submitRating({
    required String sessionId,
    required String actionToken,
    required Rating rating,
  }) async {
    submitCallCount++;
    final gate = submitGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    return _inner.submitRating(
      sessionId: sessionId,
      actionToken: actionToken,
      rating: rating,
    );
  }

  @override
  Future<void> abandonActiveSession() => _inner.abandonActiveSession();

  @override
  Future<ReviewSessionSnapshot?> getActiveSession({DateTime? now}) =>
      _inner.getActiveSession(now: now);

  @override
  Future<int> getDailyNewCardsPerDeck() => _inner.getDailyNewCardsPerDeck();

  @override
  Future<TodayProgress> getTodayProgress({DateTime? now}) =>
      _inner.getTodayProgress(now: now);

  @override
  Future<ReviewSessionSnapshot> markCurrentCardRevealed(
    String sessionId,
  ) async {
    final gate = revealGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    return _inner.markCurrentCardRevealed(sessionId);
  }

  @override
  Future<ReviewSessionSnapshot?> resumeActiveSession({DateTime? now}) =>
      _inner.resumeActiveSession(now: now);

  @override
  Future<void> setDailyNewCardsPerDeck(int limit) =>
      _inner.setDailyNewCardsPerDeck(limit);

  @override
  Future<ReviewSessionSnapshot> startAllDueSession({
    bool forceAbandonOther = false,
  }) => _inner.startAllDueSession(forceAbandonOther: forceAbandonOther);

  @override
  Future<ReviewSessionSnapshot> startOrResumeDeckSession(
    String deckId, {
    bool forceAbandonOther = false,
  }) => _inner.startOrResumeDeckSession(
    deckId,
    forceAbandonOther: forceAbandonOther,
  );

  @override
  Future<ReviewSessionSnapshot> startPracticeSession({
    String? deckId,
    List<String>? cardIds,
    bool forceAbandonOther = false,
  }) => _inner.startPracticeSession(
    deckId: deckId,
    cardIds: cardIds,
    forceAbandonOther: forceAbandonOther,
  );

  @override
  Future<void> syncSessionAfterCardEditOrDelete({
    Set<String> affectedCardIds = const <String>{},
  }) => _inner.syncSessionAfterCardEditOrDelete(
    affectedCardIds: affectedCardIds,
  );

  @override
  Stream<ReviewSessionSnapshot?> watchActiveSession({DateTime? now}) =>
      _inner.watchActiveSession(now: now);

  @override
  Stream<TodayProgress> watchTodayProgress({DateTime? now}) =>
      _inner.watchTodayProgress(now: now);
}

class _ReviewTestRig {
  _ReviewTestRig._({
    required this.db,
    required this.clock,
    required this.prefs,
    required this.scheduler,
    required this.driftReviewRepo,
    required this.reviewRepo,
    required this.deckRepo,
    required this.launcher,
  });

  static Future<_ReviewTestRig> create() async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final db = createTestDatabase();
    final clock = FakeClock(DateTime(2026, 11, 26, 10, 0));
    final scheduler = DefaultReviewScheduler(clock: clock);
    late final DriftDeckRepository deckRepo;
    final driftReviewRepo = DriftReviewRepository(
      db: db,
      scheduler: scheduler,
      prefs: prefs,
      clock: clock,
      onDailyNewLimitChanged: () => deckRepo.notifyExternalChange(),
    );
    final reviewRepo = _ControllableReviewRepository(driftReviewRepo);
    deckRepo = DriftDeckRepository(
      db: db,
      clock: clock,
      prefs: prefs,
      reviewRepositoryResolver: () => reviewRepo,
    );
    return _ReviewTestRig._(
      db: db,
      clock: clock,
      prefs: prefs,
      scheduler: scheduler,
      driftReviewRepo: driftReviewRepo,
      reviewRepo: reviewRepo,
      deckRepo: deckRepo,
      launcher: RecordingAppFeatureLauncher(),
    );
  }

  final AppDatabase db;
  final FakeClock clock;
  final SharedPreferences prefs;
  final DefaultReviewScheduler scheduler;
  final DriftReviewRepository driftReviewRepo;
  final _ControllableReviewRepository reviewRepo;
  final DriftDeckRepository deckRepo;
  final RecordingAppFeatureLauncher launcher;

  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    driftReviewRepo.dispose();
    await db.close();
  }
}

class _TestShellApp extends ConsumerWidget {
  const _TestShellApp({
    required this.home,
    this.disableAnimations = false,
  });

  final Widget home;
  final bool disableAnimations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final themeController = ref.read(themeControllerProvider.notifier);

    return PrismApp(
      title: 'mc00Flash Test',
      debugShowCheckedModeBanner: false,
      theme: themeController.lightTheme(platform: TargetPlatform.windows),
      darkTheme: themeController.darkTheme(platform: TargetPlatform.windows),
      themeMode: themeState.themeMode,
      liquidGlass: null,
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppUiLocalizationsDelegate.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppUiLocalizationsDelegate.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final wrapped = WindowHeaderShell(
          platformOverride: TargetPlatform.windows,
          child: KeyboardInsetHold(
            child: child ?? const SizedBox.shrink(),
          ),
        );
        if (!disableAnimations) {
          return wrapped;
        }
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: wrapped,
        );
      },
      home: home,
    );
  }
}

void _setViewportSize(WidgetTester tester, Size logicalSize) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(() {
    LiquidGlassHost.debugLastCapture = null;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _mountWithRig(
  WidgetTester tester,
  _ReviewTestRig rig,
  Widget home, {
  bool disableAnimations = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(rig.clock),
        sharedPreferencesProvider.overrideWithValue(rig.prefs),
        appDatabaseProvider.overrideWithValue(rig.db),
        deckRepositoryProvider.overrideWithValue(rig.deckRepo),
        reviewSchedulerProvider.overrideWithValue(rig.scheduler),
        reviewRepositoryProvider.overrideWithValue(rig.reviewRepo),
        appFeatureLauncherProvider.overrideWithValue(rig.launcher),
      ],
      child: _TestShellApp(
        home: home,
        disableAnimations: disableAnimations,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('ReviewPage keyboard, 180ms guard, lock & lifecycle', () {
    late _ReviewTestRig rig;

    void testReviewWidgets(
      String description,
      Future<void> Function(WidgetTester tester) callback,
    ) {
      testWidgets(description, (tester) async {
        LiquidGlassHost.debugLastCapture = null;
        final created = await tester.runAsync(_ReviewTestRig.create);
        rig = created!;
        try {
          await callback(tester);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(Duration.zero);
          await tester.runAsync(rig.dispose);
        }
      });
    }

    testReviewWidgets(
      'Space/Enter only reveals unrevealed card, ignores 1/2 before reveal and within 180ms guard, then evaluates after 180ms',
      (tester) async {
        _setViewportSize(tester, const Size(1100, 800));
        final deck = await rig.deckRepo.createDeck(name: '网络协议');
        await rig.deckRepo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: '状态码第一行\n状态码第二行',
            back: '0012',
            tags: const <String>['前导零', '多行'],
          ),
        );

        await _mountWithRig(
          tester,
          rig,
          ReviewPage.deck(deckId: deck.id),
        );

        // CardSurface is mounted; multi-line front is shown; back is hidden.
        expect(find.byType(CardSurface), findsWidgets);
        expect(find.text('状态码第一行\n状态码第二行'), findsOneWidget);
        expect(find.text('0012'), findsNothing);
        expect(find.text('今日第 1 / 4 次'), findsOneWidget);
        expect(find.text('本次还需 4 次'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('review_finish_early_button')),
          findsOneWidget,
        );

        // 1. Pressing 1 or 2 BEFORE reveal does nothing.
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump();
        expect(rig.reviewRepo.submitCallCount, 0);
        expect(find.text('0012'), findsNothing);

        // 2. Pressing Space reveals the card without evaluating!
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.text('0012'), findsOneWidget);
        expect(find.text('前导零'), findsOneWidget);
        expect(rig.reviewRepo.submitCallCount, 0);

        // Pressing Space or Enter AGAIN when already revealed does NOT evaluate!
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(rig.reviewRepo.submitCallCount, 0);

        // 3. Within 180 ms post-reveal guard (currently ~20ms + 80ms = 100ms < 180ms):
        // Both shortcut keys `1` / `2` AND tapping rating buttons are ignored!
        await tester.pump(const Duration(milliseconds: 80));
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey<String>('review_rate_remembered_button')),
        );
        await tester.pump();
        expect(rig.reviewRepo.submitCallCount, 0);
        expect(find.text('今日第 1 / 4 次'), findsOneWidget);

        // 4. Advance past 180 ms guard (+100ms -> total 200ms >= 180ms):
        // Pressing `2` evaluates the card and advances to step 2 / 4!
        await tester.pump(const Duration(milliseconds: 100));
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(rig.reviewRepo.submitCallCount, 1);
        expect(find.text('今日第 2 / 4 次'), findsOneWidget);
        expect(find.text('本次还需 3 次'), findsOneWidget);
        expect(find.text('0012'), findsNothing);

        // Verify Enter also reveals and disableAnimations works cleanly.
        await _mountWithRig(
          tester,
          rig,
          ReviewPage.deck(deckId: deck.id),
          disableAnimations: true,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump();
        expect(find.text('0012'), findsOneWidget);
      },
    );

    testReviewWidgets(
      'disables rating buttons and ignores repeated shortcuts while isSubmitting is true',
      (tester) async {
        _setViewportSize(tester, const Size(1100, 800));
        final deck = await rig.deckRepo.createDeck(name: '提交锁测试');
        await rig.deckRepo.saveCard(
          SaveCardInput(deckId: deck.id, front: '锁题', back: '锁答'),
        );

        await _mountWithRig(tester, rig, ReviewPage.deck(deckId: deck.id));

        // Reveal and wait past 180 ms guard.
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // Gate submitRating so it stays in-flight.
        final gate = Completer<void>();
        rig.reviewRepo.submitGate = gate;

        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump();

        expect(rig.reviewRepo.submitCallCount, 1);

        // Buttons must have `onPressed == null` while submitting.
        final forgotBtn = tester.widget<OutlinedButton>(
          find.byKey(const ValueKey<String>('review_rate_forgot_button')),
        );
        final rememberedBtn = tester.widget<FilledButton>(
          find.byKey(const ValueKey<String>('review_rate_remembered_button')),
        );
        expect(forgotBtn.onPressed, isNull);
        expect(rememberedBtn.onPressed, isNull);

        // Pressing 1, 2, ArrowRight, or E during in-flight submission does nothing!
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        await tester.pump();
        expect(rig.reviewRepo.submitCallCount, 1);
        expect(rig.launcher.cardEditorLaunches, isEmpty);

        // Release gate -> step completes and unlocks!
        gate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('今日第 2 / 4 次'), findsOneWidget);
        expect(find.text('本次还需 3 次'), findsOneWidget);
      },
    );

    testReviewWidgets(
      'edits current card via AppFeatureLauncher preserving revealed state & learning step, and Esc exits keeping active session',
      (tester) async {
        _setViewportSize(tester, const Size(1100, 800));
        final deck = await rig.deckRepo.createDeck(name: '编辑与退出');
        final card = await rig.deckRepo.saveCard(
          SaveCardInput(deckId: deck.id, front: '原问题', back: '原答案'),
        );

        rig.launcher.onOpenCardEditor = (ctx, deckId, editingCard) async {
          await rig.deckRepo.saveCard(
            SaveCardInput(
              id: editingCard!.id,
              deckId: deckId,
              front: '编辑后新问题\n带第二行',
              back: '0099',
              tags: const <String>['已修订'],
            ),
          );
          return true;
        };

        // Push ReviewPage onto a root page so Esc can pop back and test resume.
        await _mountWithRig(
          tester,
          rig,
          Builder(
            builder: (rootContext) => Center(
              child: FilledButton(
                key: const ValueKey<String>('push_review_btn'),
                onPressed: () {
                  BaseNavigator.push<void>(
                    rootContext,
                    ReviewPage.deck(deckId: deck.id),
                  );
                },
                child: const Text('进入复习'),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey<String>('push_review_btn')));
        await tester.pumpAndSettle();

        // Advance 1 remembered rep, then reveal on step 2 / 4.
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump(const Duration(milliseconds: 220));
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('今日第 2 / 4 次'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.text('原答案'), findsOneWidget);

        // Tap "编辑" button -> triggers launcher.openCardEditor -> updates card
        // in-place while keeping `isRevealed == true` and `今日第 2 / 4 次`!
        await tester.tap(
          find.byKey(const ValueKey<String>('review_edit_card_button')),
        );
        await tester.pumpAndSettle();

        expect(rig.launcher.cardEditorLaunches.length, 1);
        expect(rig.launcher.cardEditorLaunches.single.card!.id, card.id);
        expect(find.text('编辑后新问题\n带第二行'), findsOneWidget);
        expect(find.text('0099'), findsOneWidget);
        expect(find.text('已修订'), findsOneWidget);
        expect(find.text('今日第 2 / 4 次'), findsOneWidget);

        // Press Esc -> pops ReviewPage while keeping active session intact!
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('push_review_btn')),
          findsOneWidget,
        );

        final activeInDb = await rig.reviewRepo.getActiveSession();
        expect(activeInDb, isNotNull);
        expect(activeInDb!.isRevealed, isTrue);
        expect(activeInDb.remainingOperations, 3);
      },
    );

    testReviewWidgets(
      'covers empty deck guide, quota-exhausted no-due state with practice launch, conflict dialog, completed summary, and Home/Settings sections',
      (tester) async {
        _setViewportSize(tester, const Size(1100, 820));

        // 1. Empty deck onboarding state.
        final emptyDeck = await rig.deckRepo.createDeck(name: '空卡组');
        await _mountWithRig(
          tester,
          rig,
          ReviewPage.deck(deckId: emptyDeck.id),
        );
        expect(
          find.byKey(const ValueKey<String>('review_empty_deck_state')),
          findsOneWidget,
        );
        expect(find.text('新建第一张卡'), findsOneWidget);
        expect(find.text('导入 CSV'), findsOneWidget);

        // 2. Non-empty deck with daily new limit = 0 + future due card ->
        // shows next due time, daily quota exhausted banner, and free practice!
        await rig.reviewRepo.setDailyNewCardsPerDeck(0);
        final quotaDeck = await rig.deckRepo.createDeck(name: '限额卡组');
        final gradCard = await rig.deckRepo.saveCard(
          SaveCardInput(deckId: quotaDeck.id, front: '已毕业题', back: '已毕业答'),
        );
        await rig.deckRepo.saveCard(
          SaveCardInput(deckId: quotaDeck.id, front: '未引入新卡', back: '新卡答'),
        );
        final futureDueMs = rig.scheduler.computeNextDueAtMs(
          rig.clock.now(),
          1,
        );
        await rig.db.into(rig.db.cardReviewStates).insert(
          CardReviewStatesCompanion.insert(
            cardId: gradCard.id,
            streak: const Value<int>(1),
            intervalDays: const Value<int>(1),
            dueAtMs: futureDueMs,
            learningRemaining: const Value<int>(0),
            lastReviewedAtMs: rig.clock.now().millisecondsSinceEpoch,
          ),
        );

        await _mountWithRig(
          tester,
          rig,
          ReviewPage.deck(deckId: quotaDeck.id),
        );
        expect(
          find.byKey(const ValueKey<String>('review_no_due_cards_state')),
          findsOneWidget,
        );
        expect(find.textContaining('下次最近到期时间：2026-11-27 04:00'), findsOneWidget);
        expect(find.text('今日新卡已达上限'), findsOneWidget);

        // Tap "自由加练（不改动排期）" -> enters practice mode!
        await tester.tap(
          find.byKey(const ValueKey<String>('review_start_practice_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('自由加练'), findsWidgets);
        expect(find.text('已毕业题'), findsOneWidget);

        // 3. Active session conflict dialog: while quotaDeck practice session is
        // active, open another deck -> prompts AlertDialog, confirming replaces!
        await rig.reviewRepo.setDailyNewCardsPerDeck(20);
        final otherDeck = await rig.deckRepo.createDeck(name: '第二卡组');
        await rig.deckRepo.saveCard(
          SaveCardInput(deckId: otherDeck.id, front: '单张毕业题', back: '单张毕业答'),
        );

        await _mountWithRig(
          tester,
          rig,
          ReviewPage.deck(deckId: otherDeck.id),
        );
        await tester.pumpAndSettle();

        expect(find.text('结束当前复习并开始新的复习？'), findsWidgets);
        await tester.tap(
          find.byKey(const ValueKey<String>('review_conflict_confirm_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('单张毕业题'), findsOneWidget);

        // 4. Complete all 4 reps on otherDeck -> renders completed summary card!
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pump(const Duration(milliseconds: 220));
          await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
          await tester.pump(const Duration(milliseconds: 60));
        }
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('review_completed_summary_card')),
          findsOneWidget,
        );
        expect(find.text('本次复习已完成'), findsOneWidget);
        expect(find.text('1 张'), findsWidgets);

        // 5. Verify ReviewHomeSection & ReviewSettingsSection widgets.
        final activeDeck = await rig.deckRepo.createDeck(name: '首页活跃组');
        await rig.deckRepo.saveCard(
          SaveCardInput(deckId: activeDeck.id, front: 'H1', back: 'HB1'),
        );
        await rig.reviewRepo.startOrResumeDeckSession(activeDeck.id);

        await _mountWithRig(
          tester,
          rig,
          const SingleChildScrollView(
            child: Column(
              children: <Widget>[
                ReviewHomeSection(),
                ReviewSettingsSection(),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('review_home_resume_banner')),
          findsOneWidget,
        );
        expect(find.textContaining('继续上次复习（还需 4 次）'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('review_settings_preset_50')),
        );
        await tester.pumpAndSettle();
        expect(await rig.reviewRepo.getDailyNewCardsPerDeck(), 50);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testReviewWidgets(
      'mouse click on reveal and rating buttons across async submitting frames triggers zero dirty or InheritedElement assertions',
      (tester) async {
        _setViewportSize(tester, const Size(1240, 860));
        final deck = await rig.deckRepo.createDeck(name: '鼠标点击跨帧回归组');
        await rig.deckRepo.saveCard(
          SaveCardInput(
            deckId: deck.id,
            front: 'TCP 三次握手：\n1. SYN\n2. SYN+ACK',
            back: '0012',
            tags: const <String>['TCP', '前导零'],
          ),
        );

        await _mountWithRig(tester, rig, ReviewPage.deck(deckId: deck.id));

        final revealGate = Completer<void>();
        rig.reviewRepo.revealGate = revealGate;

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: const Offset(16, 16));
        await tester.pump();

        // Hover, press, and release `review_reveal_button` while `revealGate`
        // holds `isSubmitting == true` across frames (button disables itself
        // while PressSurface's release tint animation is active).
        final revealCenter = tester.getCenter(
          find.byKey(const ValueKey<String>('review_reveal_button')),
        );
        await gesture.moveTo(revealCenter);
        await tester.pump(const Duration(milliseconds: 20));
        await gesture.down(revealCenter);
        await tester.pump(const Duration(milliseconds: 16));
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));

        final disabledRevealBtn = tester.widget<FilledButton>(
          find.byKey(const ValueKey<String>('review_reveal_button')),
        );
        expect(disabledRevealBtn.onPressed, isNull);

        revealGate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.text('0012'), findsOneWidget);

        // Hover, press, and release `review_rate_remembered_button` across
        // an in-flight `submitGate` frame as well.
        final submitGate = Completer<void>();
        rig.reviewRepo.submitGate = submitGate;

        final rememberedCenter = tester.getCenter(
          find.byKey(const ValueKey<String>('review_rate_remembered_button')),
        );
        await gesture.moveTo(rememberedCenter);
        await tester.pump(const Duration(milliseconds: 20));
        await gesture.down(rememberedCenter);
        await tester.pump(const Duration(milliseconds: 16));
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));

        final disabledRememberedBtn = tester.widget<FilledButton>(
          find.byKey(const ValueKey<String>('review_rate_remembered_button')),
        );
        expect(disabledRememberedBtn.onPressed, isNull);

        submitGate.complete();
        await tester.pumpAndSettle();
        expect(find.text('今日第 2 / 4 次'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
