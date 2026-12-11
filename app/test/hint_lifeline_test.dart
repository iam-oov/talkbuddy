import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talkbuddy/models.dart';
import 'package:talkbuddy/session/session_controller.dart';
import 'package:talkbuddy/ui/call_screen.dart';

Map<String, dynamic> _phaseJson({
  required String phase,
  String difficulty = 'base',
}) =>
    {
      'type': 'phase_update',
      'state': {
        'phase': phase,
        'difficulty': difficulty,
        'unitId': 'unit-1',
        'unitTitle': 'Right Now vs. Routines',
        'cefrBand': 'A2',
        'structures': [
          {
            'pattern': 'am / is / are + verb-ing',
            'explanation': 'Use for actions happening now.',
            'examples': ['I am practicing English.'],
          },
        ],
        if (phase == 'drill' || phase == 'lesson') 'drillIndex': 1,
        if (phase == 'drill' || phase == 'lesson') 'drillTotal': 3,
        if (phase == 'drill') 'drillPrompt': 'Tell me what you are working on right now.',
        if (phase == 'conversation') 'mission': 'Contrast routines with current projects.',
        if (difficulty == 'stretched') 'stretchHint': 'Use B1 contrast connectors.',
        if (difficulty == 'stretched') 'stretchConnectors': ['while', 'even though'],
        if (phase == 'micro_drill')
          'microDrillTip': {
            'issue': 'I am practice',
            'fix': 'I am practicing',
            'why': 'Use -ing after am/is/are.',
          },
      },
    };

Map<String, dynamic> _baseHintsJson({int turnId = 1}) => {
      'type': 'turn_hints',
      'turnId': turnId,
      'difficulty': 'base',
      'hints': [
        {'kind': 'full', 'text': 'I am building a voice app right now.'},
        {'kind': 'starter', 'text': "Right now I'm working on…"},
      ],
    };

Map<String, dynamic> _stretchedHintsJson({int turnId = 2}) => {
      'type': 'turn_hints',
      'turnId': turnId,
      'difficulty': 'stretched',
      'hints': [
        {'kind': 'starter', 'text': "While I usually relax, tonight I'm…"},
      ],
    };

Widget _buildHarness(SessionController session, {double textScale = 1.0}) {
  return MaterialApp(
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark),
      useMaterial3: true,
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: ListenableBuilder(
      listenable: session,
      builder: (context, _) => CallScreen(session: session),
    ),
  );
}

void main() {
  testWidgets('shows Need a hint? in drill and conversation when listening, and reveals silently on tap', (tester) async {
    final sent = <Map<String, Object>>[];
    final session = SessionController(hintSilenceDuration: const Duration(seconds: 7))
      ..debugOnSend = sent.add;
    addTearDown(session.dispose);

    await tester.pumpWidget(_buildHarness(session));

    // Drill phase while listening with empty partial shows Need a hint?
    await session.handleServerMessage(_phaseJson(phase: 'drill'));
    await session.handleServerMessage(_baseHintsJson(turnId: 1));
    session.setStateForTest(SessionState.listening);
    await tester.pump();

    final trigger = find.byKey(const Key('need-hint-button'));
    expect(trigger, findsOneWidget);
    expect(find.text('Need a hint?'), findsOneWidget);
    expect(tester.getSize(trigger).height, greaterThanOrEqualTo(48));
    expect(find.byKey(const Key('hint-lifeline-card')), findsNothing);

    // Tapping Need a hint? reveals full + starter hints with zero audio/speaker buttons
    await tester.tap(trigger);
    await tester.pump();

    final card = find.byKey(const Key('hint-lifeline-card'));
    expect(card, findsOneWidget);
    expect(find.text('Example'), findsOneWidget);
    expect(find.text('Starter'), findsOneWidget);
    expect(find.text('I am building a voice app right now.'), findsOneWidget);
    expect(find.text("Right now I'm working on…"), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byIcon(Icons.volume_up)), findsNothing);
    expect(find.descendant(of: card, matching: find.byType(IconButton)), findsNothing);
    expect(sent, [
      {'type': 'hint_used', 'turnId': 1},
    ]);

    // Calling revealHint again does not duplicate hint_used
    session.revealHint();
    expect(sent, hasLength(1));

    // Conversation phase also renders Need a hint?
    await session.handleServerMessage(_phaseJson(phase: 'conversation'));
    await session.handleServerMessage(_baseHintsJson(turnId: 3));
    session.setStateForTest(SessionState.listening);
    await tester.pump();

    expect(find.byKey(const Key('need-hint-button')), findsOneWidget);

    // Micro-drill hides hints completely
    await session.handleServerMessage(_phaseJson(phase: 'micro_drill'));
    await tester.pump();

    expect(find.byKey(const Key('need-hint-button')), findsNothing);
    expect(find.byKey(const Key('hint-lifeline-card')), findsNothing);
  });

  testWidgets('auto-reveals after 7 seconds of silence in base difficulty and marks hint used', (tester) async {
    final sent = <Map<String, Object>>[];
    final session = SessionController(hintSilenceDuration: const Duration(seconds: 7))
      ..debugOnSend = sent.add;
    addTearDown(session.dispose);

    await tester.pumpWidget(_buildHarness(session));

    await session.handleServerMessage(_phaseJson(phase: 'drill', difficulty: 'base'));
    await session.handleServerMessage(_baseHintsJson(turnId: 1));
    session.setStateForTest(SessionState.listening);
    await tester.pump();

    // Before 7 seconds elapse, only the chip is visible
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const Key('need-hint-button')), findsOneWidget);
    expect(find.byKey(const Key('hint-lifeline-card')), findsNothing);
    expect(sent, isEmpty);

    // At 7 seconds, card auto-reveals silently and emits hint_used
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('hint-lifeline-card')), findsOneWidget);
    expect(find.text('I am building a voice app right now.'), findsOneWidget);
    expect(sent, [
      {'type': 'hint_used', 'turnId': 1},
    ]);
  });

  testWidgets('does not auto-reveal in B1 Stretch difficulty and reveals single starter only on manual tap', (tester) async {
    final sent = <Map<String, Object>>[];
    final session = SessionController(hintSilenceDuration: const Duration(seconds: 7))
      ..debugOnSend = sent.add;
    addTearDown(session.dispose);

    await tester.pumpWidget(_buildHarness(session));

    await session.handleServerMessage(_phaseJson(phase: 'conversation', difficulty: 'stretched'));
    await session.handleServerMessage(_stretchedHintsJson(turnId: 4));
    session.setStateForTest(SessionState.listening);
    await tester.pump();

    // Wait well past 7 seconds -> must stay unrevealed in stretched mode
    await tester.pump(const Duration(seconds: 10));
    expect(find.byKey(const Key('need-hint-button')), findsOneWidget);
    expect(find.byKey(const Key('hint-lifeline-card')), findsNothing);
    expect(sent, isEmpty);

    // Manual tap reveals the single B1 starter
    await tester.tap(find.byKey(const Key('need-hint-button')));
    await tester.pump();

    expect(find.byKey(const Key('hint-lifeline-card')), findsOneWidget);
    expect(find.text('B1 starter'), findsOneWidget);
    expect(find.text('Starter'), findsOneWidget);
    expect(find.text('Example'), findsNothing);
    expect(find.text("While I usually relax, tonight I'm…"), findsOneWidget);
    expect(sent, [
      {'type': 'hint_used', 'turnId': 4},
    ]);
  });

  testWidgets('hides hint chip and card and cancels auto-reveal as soon as partial speech arrives', (tester) async {
    final sent = <Map<String, Object>>[];
    final session = SessionController(hintSilenceDuration: const Duration(seconds: 7))
      ..debugOnSend = sent.add;
    addTearDown(session.dispose);

    await tester.pumpWidget(_buildHarness(session, textScale: 1.3));

    await session.handleServerMessage(_phaseJson(phase: 'drill', difficulty: 'base'));
    await session.handleServerMessage(_baseHintsJson(turnId: 1));
    session.setStateForTest(SessionState.listening);
    await tester.pump();

    expect(find.byKey(const Key('need-hint-button')), findsOneWidget);

    // Learner starts speaking after 4 seconds -> chip disappears and timer is cancelled
    await tester.pump(const Duration(seconds: 4));
    await session.handleServerMessage({'type': 'partial', 'text': 'I am working'});
    await tester.pump();

    expect(find.byKey(const Key('need-hint-button')), findsNothing);
    expect(find.byKey(const Key('hint-lifeline-card')), findsNothing);

    // Even after 7+ more seconds, auto-reveal must not fire
    await tester.pump(const Duration(seconds: 8));
    expect(session.hintRevealed, isFalse);
    expect(sent, isEmpty);
  });
}
