import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talkbuddy/core/cerebro_button.dart';
import 'package:talkbuddy/models.dart';
import 'package:talkbuddy/session/session_controller.dart';
import 'package:talkbuddy/ui/home_screen.dart';

CurriculumUnit _unit(int index, String title, String status, {String? drill, Map<String, dynamic>? scene}) =>
    CurriculumUnit.fromJson({
      'id': 'unit-$index',
      'slug': 'unit-$index',
      'orderIndex': index,
      'title': title,
      'cefrBand': 'A2',
      'summary': 'Summary of $title.',
      'structures': [
        {'pattern': 'Pattern of $title', 'explanation': 'x', 'examples': ['e']},
      ],
      'drillSeeds': [drill ?? 'Drill of $title.'],
      'todayScene': scene ??
          {
            'id': 'scene-$index',
            'title': 'Scene for $title',
            'setting': 'You chat with a friend about $title.',
            'tutorRole': 'A friendly neighbor',
            'openingQuestion': 'Hey! What are you up to today?',
          },
      'b1Stretch': {'connectors': <String>[], 'upgrades': <String>[], 'stretchPrompt': ''},
      'status': status,
      'attempts': 0,
    });

SessionController _session({
  int streak = 0,
  TutorTask? task,
  Future<DailyScene?> Function(String unitId, String? currentTitle)? sceneSwapper,
}) {
  final units = [
    _unit(
      1,
      'Right Now vs. Routines',
      'in_progress',
      drill: 'Tell me one project you are working on right now.',
      scene: {
        'id': 'seed-1-coffee',
        'title': 'Coffee Line Catch-Up',
        'setting': 'You run into a friend waiting for morning coffee.',
        'tutorRole': 'A friendly coworker in the coffee line',
        'openingQuestion': 'Hey! What are you working on today?',
      },
    ),
    _unit(2, 'How to Do Things', 'pending'),
    _unit(3, 'Telling Past Stories', 'pending'),
  ];
  return SessionController(sceneSwapper: sceneSwapper)
    ..units = units
    ..voices = const [VoiceOption(id: 'deepgram-thalia', label: 'Thalia (Aura-2)', provider: 'Deepgram', available: true)]
    ..voiceId = 'deepgram-thalia'
    ..home = HomeSnapshot(
      level: 'A2',
      streakDays: streak,
      mastered: 0,
      inProgress: 1,
      total: 12,
      recommendedUnit: units.first,
      activeTask: task,
      weakPatterns: const [],
    );
}

Future<void> _pump(WidgetTester tester, SessionController session) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CerebroScope(
    controller: CerebroController(onOpen: () {}),
    child: MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ListenableBuilder(listenable: session, builder: (_, _) => HomeScreen(session: session)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home opens the recommended unit as today\'s stop with today\'s scene and one start action', (tester) async {
    await _pump(tester, _session());

    expect(find.text('Right Now vs. Routines'), findsOneWidget);
    expect(find.text("Today's scene"), findsOneWidget);
    expect(find.text('Coffee Line Catch-Up'), findsOneWidget);
    expect(find.text('You run into a friend waiting for morning coffee.'), findsOneWidget);
    // The raw drill quote was replaced by today's daily micro-scenario
    expect(find.text('“Tell me one project you are working on right now.”'), findsNothing);
    expect(find.byKey(const Key('swap-scene')), findsOneWidget);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
    expect(find.text('Start with Thalia'), findsOneWidget);
    expect(find.text('Start a streak today'), findsOneWidget);
    // Other units stay closed: their structures are not shown
    expect(find.text('Pattern of Telling Past Stories'), findsNothing);
  });

  testWidgets('tapping swap scene replaces the displayed scenario in place', (tester) async {
    String? swappedUnitId;
    String? excludedTitle;
    final session = _session(
      sceneSwapper: (unitId, currentTitle) async {
        swappedUnitId = unitId;
        excludedTitle = currentTitle;
        return const DailyScene(
          id: 'scene-swapped',
          title: 'After-Work Gym Lobby',
          setting: 'You bump into a neighbor at the gym entrance right after work.',
          tutorRole: 'A chatty neighbor in workout gear',
          openingQuestion: 'Oh hey, you are here early! What are you training tonight?',
        );
      },
    );
    await _pump(tester, session);

    expect(find.text('Coffee Line Catch-Up'), findsOneWidget);
    await tester.tap(find.byKey(const Key('swap-scene')));
    await tester.pumpAndSettle();

    expect(swappedUnitId, 'unit-1');
    expect(excludedTitle, 'Coffee Line Catch-Up');
    expect(find.text('After-Work Gym Lobby'), findsOneWidget);
    expect(find.text('You bump into a neighbor at the gym entrance right after work.'), findsOneWidget);
    expect(find.text('Coffee Line Catch-Up'), findsNothing);
  });

  testWidgets('tapping another unit on the path opens it as today\'s stop', (tester) async {
    final session = _session();
    await _pump(tester, session);

    // The test font is wide, so later units start below the fold.
    // Tapping the numbered circle, not only the title, opens the unit.
    await tester.scrollUntilVisible(find.text('Telling Past Stories'), 300);
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();

    expect(session.activeUnit?.id, 'unit-3');
    expect(find.text('Pattern of Telling Past Stories'), findsOneWidget);
    expect(find.text('Pattern of Right Now vs. Routines'), findsNothing);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
  });

  testWidgets('the active task shows only on the unit it belongs to', (tester) async {
    final session = _session(
      streak: 3,
      task: const TutorTask(id: 't1', unitId: 'unit-1', title: 'Three right-now sentences', description: 'd', status: 'open'),
    );
    await _pump(tester, session);

    expect(find.textContaining('Three right-now sentences'), findsOneWidget);
    expect(find.text('3-day streak'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('How to Do Things'), 300);
    await tester.tap(find.text('How to Do Things'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Three right-now sentences'), findsNothing);
  });

  testWidgets('today\'s stop shows the recap of the last class on that unit', (tester) async {
    final session = _session();
    session.home = HomeSnapshot(
      level: 'A2',
      streakDays: 1,
      mastered: 0,
      inProgress: 1,
      total: 12,
      recommendedUnit: session.units.first,
      weakPatterns: const [],
      lastSession: StudySessionSummary.fromJson({
        'id': 's1',
        'unitId': 'unit-1',
        'unitTitle': 'Right Now vs. Routines',
        'turnsCount': 10,
        'naturalTurns': 6,
        'drillsCompleted': 3,
        'reachedStretch': false,
        'recapSummary': 'You described your projects with am + -ing.',
      }),
    );
    await _pump(tester, session);

    expect(find.text('Last time: You described your projects with am + -ing.'), findsOneWidget);
  });
}
