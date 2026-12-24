/*
 * Widget tests for part list filtering and ordering options (M5).
 *
 * Uses an in-process fake server (see fake_server.dart).
 */

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api.dart";
import "package:inventree/auth/auth_manager.dart";
import "package:inventree/auth/auth_method.dart";
import "package:inventree/preferences.dart";
import "package:inventree/user_profile.dart";
import "package:inventree/widget/paginator.dart";
import "package:inventree/widget/part/part_list.dart";

import "../fake_server.dart";
import "../setup.dart";
import "harness.dart";

const String profileName = "Part List Widget Test";

// Filters added for M5, which are available on every supported server
const Set<String> newFilters = {
  "locked",
  "low_stock",
  "purchaseable",
  "salable",
  "starred",
  "testable",
};

UserProfileDBManager get manager => UserProfileDBManager();

void main() {
  setupTestEnv();
  mockSharedPreferences();

  Future<FakeInvenTreeServer> connect(
    WidgetTester tester, {
    int apiVersion = 529,
  }) async {
    final server = (await tester.runAsync(
      () => FakeInvenTreeServer.start(apiVersion: apiVersion),
    ))!;

    addTearDown(server.close);

    server.always(
      "GET",
      "api/part/",
      (_) => FakeResponse(200, body: {"count": 0, "results": []}),
    );

    final UserProfile? existing = await settle(
      tester,
      manager.getProfileByName(profileName),
    );

    if (existing != null) {
      await settle(tester, manager.deleteProfile(existing));
    }

    await settle(
      tester,
      manager.addProfile(UserProfile(name: profileName, server: server.url)),
    );

    final UserProfile profile = (await settle(
      tester,
      manager.getProfileByName(profileName),
    ))!;

    addTearDown(() => manager.deleteProfile(profile));

    final result = await settle(
      tester,
      InvenTreeAuth().beginLogin(
        profile,
        PasswordAuthMethod("user", "password"),
      ),
    );

    expect(result.authenticated, isTrue);
    expect(
      await settle(tester, InvenTreeAPI().connectToServer(profile)),
      isTrue,
    );

    return server;
  }

  // Save a list option, which is removed at the end of the test
  Future<void> saveOption(
    WidgetTester tester,
    String key,
    dynamic value,
  ) async {
    final settings = InvenTreeSettingsManager();

    addTearDown(() => settings.removeValue("part_${key}"));
    await settle(tester, settings.setValue("part_${key}", value));
  }

  Future<PaginatedSearchState<PaginatedSearchWidget>> showList(
    WidgetTester tester,
    Map<String, String> filters,
  ) async {
    final list = PaginatedPartList(filters);

    await pumpScreen(tester, Scaffold(body: list));
    await idle(tester);

    return tester.state<PaginatedSearchState<PaginatedSearchWidget>>(
      find.byWidget(list),
    );
  }

  testWidgets("Selected options are sent to the server", (tester) async {
    final server = await connect(tester);

    for (final String key in {...newFilters, "on_order"}) {
      await saveOption(tester, "filter_${key}", true);
    }

    await saveOption(tester, "ordering_field", "total_in_stock");
    await saveOption(tester, "ordering_order", "-");

    final Map<String, String> filters = {"category": "3"};
    final state = await showList(tester, filters);

    expect(state.orderingOptions.keys, contains("creation_date"));

    final query = server.received("GET", "api/part/").first.query;

    for (final String key in {...newFilters, "on_order"}) {
      expect(query, containsPair(key, "true"));
    }

    expect(query, containsPair("category", "3"));
    expect(query, containsPair("ordering", "-total_in_stock"));

    // The provided filters are not modified
    expect(filters, equals({"category": "3"}));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("New filters are not applied by default", (tester) async {
    final server = await connect(tester);
    final state = await showList(tester, {});

    expect(state.filterOptions.keys, containsAll({...newFilters, "on_order"}));

    final query = server.received("GET", "api/part/").first.query;

    for (final String key in {...newFilters, "on_order"}) {
      expect(query.keys, isNot(contains(key)));
    }

    await disconnectInWidgetTest(tester);
  });

  // e.g. the "Subscribed Parts" list, available from the home screen
  testWidgets("Starred part list cannot be overridden", (tester) async {
    final server = await connect(tester);

    await saveOption(tester, "filter_starred", false);

    final state = await showList(tester, {"starred": "true"});

    expect(state.filterOptions.keys, isNot(contains("starred")));
    expect(
      server.received("GET", "api/part/").first.query,
      containsPair("starred", "true"),
    );

    await disconnectInWidgetTest(tester);
  });

  testWidgets("On order filter requires API v529", (tester) async {
    final server = await connect(tester, apiVersion: 528);

    await saveOption(tester, "filter_on_order", true);

    final state = await showList(tester, {});

    expect(state.filterOptions.keys, isNot(contains("on_order")));
    expect(
      server.received("GET", "api/part/").first.query.keys,
      isNot(contains("on_order")),
    );

    await disconnectInWidgetTest(tester);
  });
}
