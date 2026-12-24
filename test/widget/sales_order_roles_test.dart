/*
 * Widget tests for sales order actions (regression tests for B21).
 *
 * Issuing, cancelling, and allocating stock to a sales order all require the
 * "sales_order.change" role. Previously, these actions were displayed to
 * every user, and were then rejected by the server.
 *
 * Uses an in-process fake server (see fake_server.dart).
 */

import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api.dart";
import "package:inventree/auth/auth_manager.dart";
import "package:inventree/auth/auth_method.dart";
import "package:inventree/inventree/sales_order.dart";
import "package:inventree/l10.dart";
import "package:inventree/user_profile.dart";
import "package:inventree/widget/order/sales_order_detail.dart";
import "package:inventree/widget/order/so_line_detail.dart";
import "package:inventree/widget/refreshable_state.dart";

import "../fake_server.dart";
import "../setup.dart";
import "harness.dart";

const String profileName = "Sales Order Roles Widget Test";

const Map<String, dynamic> orderData = {
  "pk": 5,
  "reference": "SO-0005",
  "status": 10,
};

const Map<String, dynamic> lineData = {
  "pk": 7,
  "order": 5,
  "part": 1,
  "quantity": 10,
  "allocated": 0,
  "shipped": 0,
};

UserProfileDBManager get manager => UserProfileDBManager();

void main() {
  setupTestEnv();
  mockSharedPreferences();

  late FakeInvenTreeServer server;

  setUp(() async {
    // Images are displayed, so do not share the image cache between tests
    useNewTempDirectory();

    server = await FakeInvenTreeServer.start(apiVersion: 586);

    server.always(
      "GET",
      "api/order/so/5/",
      (_) => FakeResponse(200, body: orderData),
    );

    server.always(
      "GET",
      "api/order/so-line/7/",
      (_) => FakeResponse(200, body: lineData),
    );
  });

  tearDown(() async {
    await server.close();
  });

  // Connect to the fake server, with the given "sales_order" permissions
  Future<void> connect(WidgetTester tester, List<String> permissions) async {
    server.always(
      "GET",
      "api/user/me/roles/",
      (_) => FakeResponse(
        200,
        body: {
          "roles": {"sales_order": permissions},
          "permissions": {},
        },
      ),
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

    InvenTreeAPI().SalesOrderStatus.data = {
      "PENDING": {"key": 10, "name": "PENDING", "label": "Pending"},
    };

    addTearDown(() => InvenTreeAPI().SalesOrderStatus.data = {});
  }

  // Show [screen], and return the labels of the available actions
  Future<List<String?>> actionLabels(WidgetTester tester, Widget screen) async {
    await pumpScreen(tester, screen);
    await idle(tester);

    final state = tester.state<RefreshableState<StatefulWidget>>(
      find.byWidget(screen),
    );

    return state.actionButtons(state.context).map((a) => a.label).toList();
  }

  Widget orderScreen() =>
      SalesOrderDetailWidget(InvenTreeSalesOrder.fromJson({...orderData}));

  Widget lineScreen() =>
      SoLineDetailWidget(InvenTreeSOLineItem.fromJson({...lineData}));

  testWidgets("Order actions hidden without change role", (tester) async {
    await connect(tester, ["view"]);

    final labels = await actionLabels(tester, orderScreen());

    expect(labels, isNot(contains(L10().issueOrder)));
    expect(labels, isNot(contains(L10().cancelOrder)));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Order actions shown with change role", (tester) async {
    await connect(tester, ["view", "change"]);

    final labels = await actionLabels(tester, orderScreen());

    expect(labels, contains(L10().issueOrder));
    expect(labels, contains(L10().cancelOrder));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Line allocation hidden without change role", (tester) async {
    await connect(tester, ["view"]);

    final labels = await actionLabels(tester, lineScreen());

    // The order must be loaded, otherwise the action is always hidden
    expect(server.received("GET", "api/order/so/5/"), isNotEmpty);
    expect(labels, isNot(contains(L10().allocateStock)));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Line allocation shown with change role", (tester) async {
    await connect(tester, ["view", "change"]);

    final labels = await actionLabels(tester, lineScreen());

    expect(labels, contains(L10().allocateStock));

    await disconnectInWidgetTest(tester);
  });
}
