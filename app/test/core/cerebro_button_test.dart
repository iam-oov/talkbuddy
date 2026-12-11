import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talkbuddy/core/cerebro_button.dart';
import 'package:talkbuddy/core/core_shell.dart';
import 'package:talkbuddy/core/widgets.dart';

Widget _shell(Widget home) => CoreShell(
      title: 'TalkBuddy',
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      requireAuth: false,
      home: home,
    );

class _InlineHome extends StatelessWidget {
  const _InlineHome();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Home'), actions: const [CerebroButton()]),
        body: const Text('Home body'),
      );
}

void main() {
  testWidgets('the floating Cerebro button stays as a fallback when the app shows no inline button', (tester) async {
    await tester.pumpWidget(_shell(const Scaffold(body: Text('Plain home'))));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('core-suggestions')), findsOneWidget);
  });

  testWidgets('an inline Cerebro button replaces the floating one and opens the Cerebro menu', (tester) async {
    await tester.pumpWidget(_shell(const _InlineHome()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('core-suggestions')), findsNothing);
    expect(find.byKey(const Key('core-suggestions-inline')), findsOneWidget);

    await tester.tap(find.byKey(const Key('core-suggestions-inline')));
    await tester.pumpAndSettle();

    expect(find.text('Hablar con Cerebro'), findsOneWidget);
    expect(find.text('Mis solicitudes'), findsOneWidget);
    // The floating button must not cover the open sheet
    expect(find.byKey(const Key('core-suggestions')), findsNothing);
  });

  testWidgets('CerebroHidden hides the floating button while it is on screen and restores it afterwards', (tester) async {
    final hide = ValueNotifier(true);
    await tester.pumpWidget(_shell(
      ValueListenableBuilder<bool>(
        valueListenable: hide,
        builder: (_, hidden, _) => hidden
            ? const CerebroHidden(child: Scaffold(body: Text('Live class')))
            : const Scaffold(body: Text('Plain home')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('core-suggestions')), findsNothing);

    hide.value = false;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('core-suggestions')), findsOneWidget);
  });

  testWidgets('the floating button hides on pushed screens and comes back on the first one', (tester) async {
    await tester.pumpWidget(_shell(const Scaffold(body: _PushButton())));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('core-suggestions')), findsOneWidget);

    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsOneWidget);
    expect(find.byKey(const Key('core-suggestions')), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('core-suggestions')), findsOneWidget);
  });

  test('coreFormatDateTime reads as today, yesterday or a short date', () {
    final now = DateTime(2026, 12, 10, 21, 0);
    expect(coreFormatDateTime(DateTime(2026, 12, 10, 19, 49), now: now), 'Hoy 19:49');
    expect(coreFormatDateTime(DateTime(2026, 12, 9, 8, 5), now: now), 'Ayer 08:05');
    expect(coreFormatDateTime(DateTime(2026, 11, 3, 15, 11), now: now), '3 nov 15:11');
    expect(coreFormatDateTime(DateTime(2025, 2, 1, 9, 0), now: now), '1 feb 2025');
  });
}

class _PushButton extends StatelessWidget {
  const _PushButton();

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const Scaffold(appBar: _BackBar(), body: Text('Details'))),
          ),
          child: const Text('Open details'),
        ),
      );
}

class _BackBar extends StatelessWidget implements PreferredSizeWidget {
  const _BackBar();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(title: const Text('Details page'));
}
