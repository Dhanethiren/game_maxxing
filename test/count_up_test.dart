import 'dart:io';
import 'dart:math';

import 'package:blox/ui/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // The real font: its "1" is a third narrower than its "0".
  setUpAll(() async {
    final bold = File('assets/fonts/Fredoka-Bold.ttf').readAsBytesSync();
    final font = FontLoader('Fredoka')
      ..addFont(Future.value(ByteData.sublistView(bold)));
    await font.load();
  });

  const style = TextStyle(
    fontFamily: 'Fredoka',
    fontSize: 48,
    fontWeight: FontWeight.w700,
  );
  Future<void> show(WidgetTester tester, Widget number) => tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: DefaultTextStyle(style: style, child: number),
      ),
    ),
  );
  final number = find.descendant(
    of: find.byType(CountUp),
    matching: find.byType(Row),
  );
  String digits(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(of: number, matching: find.byType(Text)),
      )
      .map((t) => t.data)
      .join();

  testWidgets('a number that rests is set like plain text', (tester) async {
    for (final value in [0, 7, 1840, 2111]) {
      await show(tester, Text('$value', style: style));
      final plain = tester.getSize(find.text('$value'));
      await show(tester, CountUp(value, style: style));
      expect(digits(tester), '$value');
      expect(tester.getSize(number).width, closeTo(plain.width, 0.01));
      expect(tester.getSize(number).height, plain.height);
      expect(find.bySemanticsLabel('$value'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a number never shakes while it counts', (tester) async {
    for (final (from, to) in [(97, 201), (1840, 2111), (0, 1111)]) {
      await show(tester, CountUp(from, style: style));
      await show(tester, CountUp(to, style: style));
      var left = tester.getRect(number).left, step = 0.0, count = from;
      for (var frame = 0; frame < 60; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        final next = tester.getRect(number).left;
        step = max(step, (next - left).abs());
        left = next;
        expect(int.parse(digits(tester)), greaterThanOrEqualTo(count));
        count = int.parse(digits(tester));
      }
      expect(count, to);
      // Plain text jumps by 13, half a digit, from 99 to 100.
      expect(step, lessThan(5), reason: '$from to $to');
      await show(tester, const SizedBox());
    }
  });
}
