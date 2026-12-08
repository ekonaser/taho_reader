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
    expect(find.text('Card'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'place country dropdown shows a country and its tachograph code',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: AnalogG1EditorScreen()));

      final scrollable = find.byType(Scrollable).first;
      final addPlace = find.byTooltip('Add place');
      await tester.scrollUntilVisible(addPlace, 300, scrollable: scrollable);
      await tester.tap(addPlace);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ExpansionTile).last);
      await tester.pumpAndSettle();

      final countryDropdown = find.byKey(const ValueKey('place-country-0'));
      await tester.ensureVisible(countryDropdown);
      await tester.pumpAndSettle();
      await tester.tap(countryDropdown);
      await tester.pumpAndSettle();
      expect(find.text('Albania, 2'), findsOneWidget);

      await tester.tap(find.text('Albania, 2'));
      await tester.pumpAndSettle();
      expect(find.text('Albania, 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
