import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api_form.dart";
import "package:inventree/main.dart" as app;
import "package:inventree/widget/refreshable_state.dart";

/*
 * Waiting, tapping and reading the screen.
 *
 * Does not use pumpAndSettle: the app shows endless progress animations while it loads.
 */
class Screen {
  Screen(this.tester);

  final WidgetTester tester;

  static const Duration patience = Duration(seconds: 30);

  Future<void> startApp() async {
    final testErrorHandler = FlutterError.onError;

    await app.main();

    // The app replaces the error handler, which would hide framework errors
    FlutterError.onError = testErrorHandler;
  }

  // Wait until [condition] holds, or fail with what the screen shows instead
  Future<void> waitFor(String expected, bool Function() condition) async {
    final deadline = DateTime.now().add(patience);

    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail("Expected ${expected}, but it shows: ${visibleTexts()}");
      }

      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> waitForOne(Finder finder, String what) =>
      waitFor(what, () => finder.evaluate().length == 1);

  /*
   * Wait until exactly one widget matches and nothing covers it, then tap it.
   * A snackbar covers the top bar of the app for five seconds.
   */
  Future<void> tap(Finder finder, String what) async {
    await waitForOne(finder.hitTestable(), "${what}, ready to tap");
    await tester.tap(finder.hitTestable());

    // Let the page transition finish, so that the old page is gone
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  /*
   * True once a page has its data from the server.
   * Nothing on the screen tells: until then a page can show starting values, such as 0.
   */
  bool isLoaded(Type page) {
    final finder = find.byType(page);

    return finder.evaluate().length == 1 &&
        tester.state<RefreshableState>(finder).loaded;
  }

  // The menu behind the round "..." button of a page
  Finder actionMenu(Type page) => find.descendant(
    of: find.byType(page),
    matching: find.byIcon(Icons.more_horiz),
  );

  Future<void> openAction(Type page, String label) async {
    await tap(actionMenu(page), "the '...' button");
    await tap(find.text(label), "'${label}' in the menu");
  }

  // The save button of a form has no label, and its icon depends on the form
  Future<void> saveForm(IconData icon) async {
    await tap(
      find.descendant(
        of: find.byType(APIFormWidget),
        matching: find.widgetWithIcon(IconButton, icon),
      ),
      "the save button of the form",
    );
  }

  Finder field(String label) => find.byWidgetPredicate((widget) {
    if (widget is! TextField) return false;

    // Required fields have an asterisk
    final String? text = widget.decoration?.labelText;
    return text == label || text == "${label}*";
  }, description: "text field '${label}'");

  Future<void> enter(String label, String text) async {
    await waitForOne(field(label), "a field '${label}'");
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  // Text inside an input field
  String fieldValue(String label) => tester
      .widget<EditableText>(
        find.descendant(of: field(label), matching: find.byType(EditableText)),
      )
      .controller
      .text;

  // The row with exactly this title, within a page
  Finder row(Type page, String title) => find.descendant(
    of: find.byType(page),
    matching: find.byWidgetPredicate((widget) {
      if (widget is! ListTile) return false;

      final Widget? text = widget.title;
      return text is Text && text.data == title;
    }, description: "row '${title}'"),
  );

  // The other texts in that row, in order. Null if there is not exactly one such row
  List<String>? rowTexts(Type page, String title) {
    final finder = row(page, title);

    if (finder.evaluate().length != 1) return null;

    return textsIn(finder)..remove(title);
  }

  // The same for a title which several rows can have: one list of texts per row
  List<List<String>> allRowTexts(Type page, String title) {
    final finder = row(page, title);

    return [
      for (int i = 0; i < finder.evaluate().length; i++)
        textsIn(finder.at(i))..remove(title),
    ];
  }

  List<String> textsIn(Finder finder) => tester
      .widgetList(find.descendant(of: finder, matching: find.byType(Text)))
      .map((widget) => (widget as Text).data ?? "")
      .where((text) => text.isNotEmpty)
      .toList();

  List<String> visibleTexts() => tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data ?? "")
      .where((text) => text.isNotEmpty)
      .toList();
}
