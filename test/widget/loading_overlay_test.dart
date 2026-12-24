/*
 * Tests for the full screen loading indicator
 */

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:inventree/widget/progress.dart";

void main() {
  final indicator = find.byType(CircularProgressIndicator);

  Future<BuildContext> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    return tester.element(find.byType(Scaffold));
  }

  // Run the pending insertion, then build the inserted entry
  Future<void> pumpOverlay(WidgetTester tester) async {
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();
  }

  tearDown(LoadingOverlay.hide);

  testWidgets("is shown and hidden", (tester) async {
    final context = await pumpPage(tester);

    LoadingOverlay.show(context);
    LoadingOverlay.show(context);
    await pumpOverlay(tester);
    expect(indicator, findsOneWidget);

    LoadingOverlay.hide();
    await tester.pump();
    expect(indicator, findsNothing);
  });

  testWidgets("is not shown if hidden within the same frame", (tester) async {
    final context = await pumpPage(tester);

    LoadingOverlay.show(context);
    LoadingOverlay.hide();
    await pumpOverlay(tester);

    expect(indicator, findsNothing);
  });

  testWidgets("can be shown again within the same frame", (tester) async {
    final context = await pumpPage(tester);

    LoadingOverlay.show(context);
    LoadingOverlay.hide();
    LoadingOverlay.show(context);
    await pumpOverlay(tester);
    expect(indicator, findsOneWidget);

    LoadingOverlay.hide();
    await tester.pump();
    expect(indicator, findsNothing);
  });
}
