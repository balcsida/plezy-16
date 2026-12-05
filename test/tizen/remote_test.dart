import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/focusable_wrapper.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/main.dart' show remoteKeyLogLine;

void main() {
  for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.select]) {
    testWidgets('TV ${key.keyLabel}: held OK activates once; Back bubbles once', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      var selected = 0;
      var back = 0;
      await tester.pumpWidget(
        InputModeTracker(
          child: MaterialApp(
            home: Scaffold(
              body: Focus(
                onKeyEvent: (_, event) {
                  if (event.logicalKey == LogicalKeyboardKey.goBack && event is KeyDownEvent) {
                    back++;
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: FocusableWrapper(
                  focusNode: node,
                  onSelect: () => selected++,
                  child: const SizedBox(width: 80, height: 40),
                ),
              ),
            ),
          ),
        ),
      );
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(key);
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyUpEvent(key);
      await tester.pump();
      expect(selected, 1);
      // Use the binding's KeyMessage path so FocusManager receives the event.
      // Escape is a physical surrogate for logical GoBack, not a TV mapping claim.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
      await tester.pump();
      expect(back, 1);
      expect(node.hasFocus, isTrue);
    }, skip: !const bool.fromEnvironment('TIZEN_BUILD'));
  }

  test('the key log names navigation keys and never what a key types', () {
    KeyDownEvent down(LogicalKeyboardKey logical, PhysicalKeyboardKey physical, [String? character]) =>
        KeyDownEvent(physicalKey: physical, logicalKey: logical, character: character, timeStamp: Duration.zero);
    final focus = FocusNode();
    addTearDown(focus.dispose);

    expect(
      remoteKeyLogLine(down(LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp), focus),
      startsWith('Key Arrow Up → '),
    );
    expect(
      remoteKeyLogLine(down(LogicalKeyboardKey.enter, PhysicalKeyboardKey.enter, '\r'), null),
      'Key Enter → nothing',
    );
    expect(remoteKeyLogLine(down(LogicalKeyboardKey.digit4, PhysicalKeyboardKey.digit4, '4'), focus), isNull);
    expect(remoteKeyLogLine(down(LogicalKeyboardKey.keyA, PhysicalKeyboardKey.keyA, 'a'), focus), isNull);
    expect(
      remoteKeyLogLine(
        KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.arrowUp,
          logicalKey: LogicalKeyboardKey.arrowUp,
          timeStamp: Duration.zero,
        ),
        focus,
      ),
      isNull,
    );
  });
}
