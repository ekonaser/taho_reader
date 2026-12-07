import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taho_reader/analog_g1_editor.dart';

void main() {
  testWidgets('activity options fit a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AnalogG1EditorScreen()));

    final scrollable = find.byType(Scrollable).first;
    final addDay = find.byTooltip('Add activity day');
    await tester.scrollUntilVisible(addDay, 300, scrollable: scrollable);
    await tester.tap(addDay);
    await tester.pumpAndSettle();

    final addEntry = find.text('Add activity entry');
    await tester.scrollUntilVisible(addEntry, 300, scrollable: scrollable);
    await tester.tap(addEntry);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Crew'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('No card'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
