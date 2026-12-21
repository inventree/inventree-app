import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/widget/home.dart";
import "package:inventree/widget/search.dart";

import "../support/screen.dart";

// The search over everything, opened from the bottom bar
class SearchRobot {
  SearchRobot(this.screen);

  final Screen screen;

  // From the home screen
  Future<void> search(String text) async {
    await screen.tap(
      screen.row(InvenTreeHomePage, "Parts"),
      "'Parts' on the home screen",
    );
    await screen.tap(
      find.descendant(
        of: find.byType(BottomAppBar),
        matching: find.byIcon(TablerIcons.search),
      ),
      "the search button in the bottom bar",
    );

    final input = find.descendant(
      of: find.byType(SearchWidget),
      matching: find.byType(TextField),
    );
    await screen.waitForOne(input, "the search field");
    await screen.tester.enterText(input, text);
  }

  // Open the results of one kind, e.g. "Parts"
  Future<void> openResults(String kind) async {
    await screen.tap(
      screen.row(SearchWidget, kind),
      "'${kind}' in the search results",
    );
  }

  Future<void> expectResultCount(String kind, int count) async {
    await screen.waitFor(
      "'${kind}: ${count}' in the search results",
      () => screen.rowTexts(SearchWidget, kind)?.join() == "${count}",
    );
  }
}
