/*
 * Widget tests for build order list options (regression tests for B12).
 *
 * The server silently ignores unknown filters and ordering fields,
 * so options which it does not support appear to work, but do nothing.
 *
 * No server is required.
 */

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/preferences.dart";
import "package:inventree/widget/build/build_item_list.dart";
import "package:inventree/widget/build/build_line_list.dart";
import "package:inventree/widget/paginator.dart";

import "../setup.dart";
import "harness.dart";

// Filters supported by the "build/line/" endpoint (BuildLineFilter)
const Set<String> buildLineFilters = {
  "allocated",
  "assembly",
  "available",
  "consumable",
  "optional",
  "testable",
  "tracked",
};

// Ordering fields supported by the "build/item/" endpoint (BuildItemList)
const Set<String> buildItemOrdering = {
  "IPN",
  "location",
  "part",
  "quantity",
  "reference",
  "sku",
};

void main() {
  setupTestEnv();
  mockSharedPreferences();

  Future<PaginatedSearchState<PaginatedSearchWidget>> showList(
    WidgetTester tester,
    PaginatedSearchWidget list,
  ) async {
    await pumpScreen(tester, Scaffold(body: list));

    // Wait for the list to load. This opens the (shared) preferences database,
    // which would never finish opening if the test ended before then,
    // and so would block any later test which uses it.
    await waitUntil(
      tester,
      () => find.byType(NoResultsWidget).evaluate().isNotEmpty,
      reason: "List did not finish loading",
    );

    return tester.state<PaginatedSearchState<PaginatedSearchWidget>>(
      find.byWidget(list),
    );
  }

  testWidgets("Build line filters are supported", (tester) async {
    final state = await showList(tester, const PaginatedBuildLineList({}));

    expect(state.filterOptions, isNotEmpty);
    expect(buildLineFilters, containsAll(state.filterOptions.keys));
  });

  testWidgets("Build item ordering is supported", (tester) async {
    final state = await showList(tester, const PaginatedBuildItemList({}));

    expect(state.orderingOptions, isNotEmpty);
    expect(buildItemOrdering, containsAll(state.orderingOptions.keys));
  });

  testWidgets("Saved ordering which was removed is replaced", (tester) async {
    const String key = "build_item_ordering_field";

    final settings = InvenTreeSettingsManager();

    addTearDown(() => settings.removeValue(key));

    final state = await showList(tester, const PaginatedBuildItemList({}));

    await settle(tester, settings.setValue(key, "stock_item"));

    expect(await settle(tester, state.orderingField()), equals("part"));
  });
}
