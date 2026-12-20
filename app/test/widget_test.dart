import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talkbuddy/audio/pcm_speaker.dart';
import 'package:talkbuddy/audio/speaker.dart';
import 'package:talkbuddy/core/mailbox/cerebro_client.dart';
import 'package:talkbuddy/core/mailbox/mailbox_screen.dart';
import 'package:talkbuddy/main.dart' show AppTheme;
import 'package:talkbuddy/models.dart';
import 'package:talkbuddy/session/session_controller.dart';
import 'package:talkbuddy/ui/call_screen.dart';
import 'package:talkbuddy/ui/correction_card.dart';
import 'package:talkbuddy/ui/recap_screen.dart';

void main() {
  test('latestRequests keeps only the 5 newest requests, newest first', () {
    final requests = [
      for (var i = 1; i <= 7; i++)
        CerebroRequest(
          id: i,
          text: 'Request $i',
          status: 'built',
          statusLabel: 'Built',
          createdAt: DateTime(2026, 1, i),
        ),
    ]..shuffle();
    final latest = latestRequests(requests);
    expect(latest.map((r) => r.id), [7, 6, 5, 4, 3]);
    expect(latestRequests(requests.take(2).toList()).length, 2);
  });

  test('SentenceBuffer releases each sentence as soon as it is complete', () {
    final buffer = SentenceBuffer();
    expect(buffer.add('That sounds fun! What did'), ['That sounds fun!']);
    expect(buffer.add(' you cook? I love'), ['What did you cook?']);
    expect(buffer.add(' pasta'), isEmpty);
    expect(buffer.flush(), 'I love pasta');
    expect(buffer.flush(), isNull);
  });

  test('CorrectionCard parses the backend JSON', () {
    final card = CorrectionCard.fromJson({
      'was_fine': false,
      'natural_version': "I'm 30 years old.",
      'structure_notes': [
        {'issue': 'I have 30 years', 'fix': "I'm 30 years old", 'why': 'English uses "be" for age.'},
      ],
      'pronunciation': null,
    });
    expect(card.wasFine, isFalse);
    expect(card.notes.single.fix, "I'm 30 years old");
    expect(card.pronunciationWord, isNull);
  });

  testWidgets('a fine turn shows only the small confirmation', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CorrectionCardView(
          card: CorrectionCard(wasFine: true, naturalVersion: 'ok', notes: []),
        ),
      ),
    ));
    expect(find.text('Sounded natural'), findsOneWidget);
    expect(find.text('More natural'), findsNothing);
  });

  testWidgets('a correction always shows the natural sentence inline without a toggle', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CorrectionCardView(
          card: CorrectionCard(
            wasFine: false,
            naturalVersion: 'I went to the store yesterday.',
            notes: [StructureNote(issue: 'I go', fix: 'I went', why: 'Past time needs past tense.')],
            pronunciationWord: 'thought',
            pronunciationTip: 'Say "thawt".',
          ),
        ),
      ),
    ));
    expect(find.text('I went to the store yesterday.'), findsOneWidget);
    expect(find.textContaining('I went', findRichText: true), findsWidgets);
    expect(find.textContaining('thought', findRichText: true), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off), findsNothing);
    expect(find.byType(IconButton), findsNothing);
  });

  test('decodeAudioFrame splits 4-byte turnId and PCM payload', () {
    final frame = Uint8List.fromList([0, 0, 0, 7, 10, 20, 30, 40]);
    final decoded = decodeAudioFrame(frame);
    expect(decoded, isNotNull);
    expect(decoded!.$1, 7);
    expect(decoded.$2, Uint8List.fromList([10, 20, 30, 40]));
    expect(decodeAudioFrame(Uint8List.fromList([0, 0, 0, 7])), isNull);
  });

  test('spokenTextForBytes keeps only sentences that started playing', () {
    const marks = [(0, 'Sounds fun!'), (48000, 'What did you cook?')];
    expect(spokenTextForBytes(marks, 0), '');
    expect(spokenTextForBytes(marks, 24000), 'Sounds fun!');
    expect(spokenTextForBytes(marks, 50000), 'Sounds fun! What did you cook?');
  });

  test('VoiceOption parses JSON and produces compact AppBar label', () {
    final voice = VoiceOption.fromJson({
      'id': 'deepgram-thalia',
      'label': 'Thalia (Aura-2)',
      'provider': 'Deepgram',
      'available': true,
    });
    expect(voice.id, 'deepgram-thalia');
    expect(voice.shortLabel, 'Thalia');
    expect(voice.available, isTrue);
  });

  test('LivePhaseState parses adaptive B1 stretch fields from backend JSON', () {
    final phase = LivePhaseState.fromJson({
      'phase': 'drill',
      'difficulty': 'stretched',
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
      'drillIndex': 3,
      'drillTotal': 3,
      'drillPrompt': 'Contrast your routine with tonight.',
      'stretchHint': 'Combine clauses with although or while.',
      'stretchConnectors': ['while', 'even though'],
    });
    expect(phase.isStretched, isTrue);
    expect(phase.drillIndex, 3);
    expect(phase.stretchConnectors, ['while', 'even though']);
  });

  testWidgets('RecapScreen renders mastery status, B1 stretch badge, scene subtitle, and next micro-task', (tester) async {
    var closed = false;
    await tester.pumpWidget(MaterialApp(
      home: RecapScreen(
        recap: const SessionRecap(
          sessionId: 's1',
          unitId: 'u1',
          unitTitle: 'Right Now vs. Routines',
          summary: 'Solid work contrasting habits and current projects.',
          wins: ['Used am + -ing cleanly.'],
          focusNext: ['Watch irregular past verbs.'],
          unitStatus: 'mastered',
          drillsCompleted: 3,
          turnsCount: 6,
          naturalTurns: 5,
          reachedStretch: true,
          nextTaskTitle: 'Tell a quick story',
          nextTaskDescription: 'Use 3 past-tense verbs next session.',
          scene: DailyScene(
            id: 'scene-1',
            title: 'Coffee Line Catch-Up',
            setting: 'You run into a friend waiting for morning coffee.',
            tutorRole: 'A friendly coworker in the coffee line',
            openingQuestion: 'Hey! What are you working on today?',
          ),
        ),
        onDone: () => closed = true,
      ),
    ));

    expect(find.text('Unit Mastered'), findsOneWidget);
    expect(find.text('B1 Stretch Reached'), findsOneWidget);
    expect(find.text('Scene: Coffee Line Catch-Up'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tell a quick story'), 200);
    expect(find.text('Tell a quick story'), findsOneWidget);
    await tester.tap(find.text('Back to Home'));
    expect(closed, isTrue);
  });

  test('DailyScene serializes cleanly and LivePhaseState parses active scene', () {
    const scene = DailyScene(
      id: 'scene-1',
      title: 'Coffee Line Catch-Up',
      setting: 'You run into a friend waiting for morning coffee.',
      tutorRole: 'A friendly coworker in the coffee line',
      openingQuestion: 'Hey! What are you working on today?',
    );
    final roundTripped = DailyScene.fromJson(scene.toJson());
    expect(roundTripped.id, scene.id);
    expect(roundTripped.title, scene.title);
    expect(roundTripped.setting, scene.setting);
    expect(roundTripped.tutorRole, scene.tutorRole);
    expect(roundTripped.openingQuestion, scene.openingQuestion);

    final phase = LivePhaseState.fromJson({
      'phase': 'conversation',
      'difficulty': 'base',
      'unitId': 'unit-1',
      'unitTitle': 'Right Now vs. Routines',
      'cefrBand': 'A2',
      'structures': const <Map<String, dynamic>>[],
      'mission': 'Keep am/is/are + -ing for now and simple present for routines.',
      'scene': scene.toJson(),
    });
    expect(phase.scene?.title, 'Coffee Line Catch-Up');
    expect(phase.scene?.tutorRole, 'A friendly coworker in the coffee line');
  });

  testWidgets('CallScreen displays the active scene card during guided conversation', (tester) async {
    final session = SessionController()
      ..state = SessionState.listening
      ..livePhase = const LivePhaseState(
        phase: 'conversation',
        difficulty: 'base',
        unitId: 'unit-1',
        unitTitle: 'Right Now vs. Routines',
        cefrBand: 'A2',
        structures: [],
        mission: 'Contrast routines with what you are doing right now.',
        scene: DailyScene(
          id: 'scene-1',
          title: 'Coffee Line Catch-Up',
          setting: 'You run into a friend waiting for morning coffee.',
          tutorRole: 'A friendly coworker in the coffee line',
          openingQuestion: 'Hey! What are you working on today?',
        ),
      );

    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: CallScreen(session: session),
      ),
    ));
    await tester.pump();

    expect(find.text('Coffee Line Catch-Up'), findsOneWidget);
    expect(find.text('You run into a friend waiting for morning coffee.'), findsOneWidget);
    expect(find.text('Role: A friendly coworker in the coffee line'), findsOneWidget);
    expect(find.text('Active focus'), findsOneWidget);
  });

  test('AppTheme uses the pastel palette in light and dark', () {
    final lightTheme = AppTheme.light();
    final darkTheme = AppTheme.dark();
    final light = lightTheme.colorScheme;
    final dark = darkTheme.colorScheme;

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);

    expect(light.primary, const Color(0xFF7B61C4));
    expect(light.primaryContainer, const Color(0xFFE3D7FF));
    expect(light.secondaryContainer, const Color(0xFFCDEEE2));
    expect(light.tertiaryContainer, const Color(0xFFFFDDD5));
    expect(light.surface, const Color(0xFFFAF6FD));
    expect(lightTheme.scaffoldBackgroundColor, light.surface);

    expect(dark.primary, const Color(0xFFCCB8FF));
    expect(dark.secondary, const Color(0xFFA8E6CF));
    expect(dark.tertiary, const Color(0xFFFFC4B8));
    expect(dark.surface, const Color(0xFF181520));
    expect(darkTheme.scaffoldBackgroundColor, dark.surface);

    expect(AppTheme.stretchContainer(Brightness.light), const Color(0xFFF3D5F7));
    expect(AppTheme.stretchContainer(Brightness.dark), const Color(0xFF4D2B57));
    expect(AppTheme.listeningAccent(Brightness.light), const Color(0xFF55A8A2));
    expect(AppTheme.listeningAccent(Brightness.dark), const Color(0xFFA0E4DE));
  });

  testWidgets('RecapScreen styles the B1 Stretch chip with the pastel stretch container', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: RecapScreen(
        recap: const SessionRecap(
          sessionId: 's1',
          unitId: 'u1',
          unitTitle: 'Right Now vs. Routines',
          summary: 'Great job.',
          wins: [],
          focusNext: [],
          unitStatus: 'in_progress',
          drillsCompleted: 3,
          turnsCount: 4,
          naturalTurns: 3,
          reachedStretch: true,
        ),
        onDone: () {},
      ),
    ));

    final chips = tester.widgetList<Chip>(find.byType(Chip)).toList();
    final stretchChip = chips.singleWhere((chip) => (chip.label as Text).data == 'B1 Stretch Reached');
    expect(stretchChip.backgroundColor, AppTheme.stretchContainer(Brightness.light));
  });
}
