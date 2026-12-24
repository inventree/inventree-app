/*
 * Widget tests for purchase order actions and fields (M14).
 *
 * Uses an in-process fake server (see fake_server.dart).
 */

import "package:dropdown_search/dropdown_search.dart";
import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api.dart";
import "package:inventree/api_form.dart";
import "package:inventree/auth/auth_manager.dart";
import "package:inventree/auth/auth_method.dart";
import "package:inventree/inventree/purchase_order.dart";
import "package:inventree/l10.dart";
import "package:inventree/user_profile.dart";
import "package:inventree/widget/order/purchase_order_detail.dart";
import "package:inventree/widget/refreshable_state.dart";

import "../fake_server.dart";
import "../setup.dart";
import "harness.dart";

const String profileName = "Purchase Order Widget Test";

const String orderUrl = "api/order/po/5/";

const int PENDING = 10;
const int PLACED = 20;
const int ON_HOLD = 25;
const int COMPLETE = 30;

UserProfileDBManager get manager => UserProfileDBManager();

Map<String, dynamic> related(String label, String model, String url) => {
  "type": "related field",
  "label": label,
  "model": model,
  "api_url": url,
};

void main() {
  setupTestEnv();
  mockSharedPreferences();

  late Map<String, dynamic> order;

  setUp(() {
    order = {
      "pk": 5,
      "reference": "PO-0005",
      "status": PLACED,
      "supplier": 2,
      "address": 31,
      "address_detail": {"pk": 31, "line1": "1 Supplier St", "country": "AU"},
      "receiving_company": 3,
      "delivery_address": 32,
      "delivery_address_detail": {
        "pk": 32,
        "line1": "2 Dock Rd",
        "line2": "",
        "postal_city": "Hobart",
      },
      "order_currency": "AUD",
    };
  });

  Future<FakeInvenTreeServer> connect(
    WidgetTester tester, {
    int apiVersion = 607,
  }) async {
    final server = (await tester.runAsync(
      () => FakeInvenTreeServer.start(apiVersion: apiVersion),
    ))!;

    addTearDown(server.close);

    server.always(
      "GET",
      "api/user/me/roles/",
      (_) => FakeResponse(
        200,
        body: {
          "roles": {
            "purchase_order": ["view", "add", "change"],
          },
          "permissions": {},
        },
      ),
    );

    server.always("GET", orderUrl, (_) => FakeResponse(200, body: order));

    // Placeholder image (not found, so that it is not cached)
    server.always(
      "GET",
      InvenTreeAPI.staticThumb.replaceFirst("/", ""),
      (_) => FakeResponse(404),
    );

    server.always(
      "GET",
      "api/order/po-line/",
      (_) => FakeResponse(200, body: {"count": 0, "results": []}),
    );

    for (final entry in {3: "Internal One", 4: "Internal Two"}.entries) {
      server.always(
        "GET",
        "api/company/${entry.key}/",
        (_) => FakeResponse(200, body: {"pk": entry.key, "name": entry.value}),
      );
    }

    server.always(
      "GET",
      "api/company/",
      (_) => FakeResponse(
        200,
        body: {
          "count": 1,
          "results": [
            {"pk": 4, "name": "Internal Two"},
          ],
        },
      ),
    );

    for (final int pk in [31, 32]) {
      server.always(
        "GET",
        "api/company/address/${pk}/",
        (_) => FakeResponse(
          200,
          body: {"pk": pk, "title": "Address ${pk}", "line1": "Line ${pk}"},
        ),
      );
    }

    server.always(
      "GET",
      "api/company/address/",
      (_) => FakeResponse(200, body: {"count": 0, "results": []}),
    );

    server.always(
      "OPTIONS",
      orderUrl,
      (_) => FakeResponse(
        200,
        body: {
          "actions": {
            "PUT": {
              "reference": {"type": "string", "label": "Reference"},
              "order_currency": {"type": "string", "label": "Order Currency"},
              "address": related(
                "Supplier Address",
                "address",
                "/api/company/address/",
              ),
              "receiving_company": {
                ...related("Receiving Company", "company", "/api/company/"),
                "default": 3,
              },
              "delivery_address": related(
                "Delivery Address",
                "address",
                "/api/company/address/",
              ),
            },
          },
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

    // Must remain populated, otherwise the codes are reloaded from the server
    InvenTreeAPI().PurchaseOrderStatus.data = {
      "PENDING": {"key": PENDING, "name": "PENDING", "label": "Pending"},
      "PLACED": {"key": PLACED, "name": "PLACED", "label": "Placed"},
      "ON_HOLD": {"key": ON_HOLD, "name": "ON_HOLD", "label": "On Hold"},
      "COMPLETE": {"key": COMPLETE, "name": "COMPLETE", "label": "Complete"},
    };

    addTearDown(() => InvenTreeAPI().PurchaseOrderStatus.data = {});

    // Wait for the requests started by the connection to complete
    await idle(tester);

    return server;
  }

  Future<RefreshableState<StatefulWidget>> showOrder(
    WidgetTester tester,
  ) async {
    final screen = PurchaseOrderDetailWidget(
      InvenTreePurchaseOrder.fromJson({...order}),
    );

    await pumpScreen(tester, screen);
    await idle(tester);

    return tester.state<RefreshableState<StatefulWidget>>(
      find.byWidget(screen),
    );
  }

  // Edit only the specified fields (the fake server does not define them all)
  Future<void> openEditForm(WidgetTester tester) async {
    const Key home = Key("home");

    await pumpScreen(tester, const Scaffold(key: home));

    final model = InvenTreePurchaseOrder.fromJson({...order});
    final fields = model.formFields();

    fields.removeWhere(
      (key, _) => ![
        "order_currency",
        "address",
        "receiving_company",
        "delivery_address",
      ].contains(key),
    );

    model.editForm(
      tester.element(find.byKey(home)),
      "Edit",
      fields: fields,
      formHandler: PurchaseOrderFormState(),
    );

    await waitUntil(
      tester,
      () => find.byType(APIFormWidget).evaluate().isNotEmpty,
    );
    await idle(tester);
  }

  Future<Map<String, dynamic>> submit(
    WidgetTester tester,
    FakeInvenTreeServer server,
  ) async {
    await tester.tap(find.byIcon(TablerIcons.device_floppy));
    await waitUntil(
      tester,
      () => server.received("PATCH", orderUrl).isNotEmpty,
      reason: "form submitted",
    );
    await idle(tester);

    return server.received("PATCH", orderUrl).single.json;
  }

  testWidgets("Order can be placed on hold", (tester) async {
    final server = await connect(tester);
    final state = await showOrder(tester);

    server.always("POST", "${orderUrl}hold/", (_) {
      order["status"] = ON_HOLD;
      return FakeResponse(201, body: {});
    });

    Iterable<String?> labels() =>
        state.actionButtons(state.context).map((a) => a.label);

    expect(labels(), contains(L10().holdOrder));
    expect(labels(), isNot(contains(L10().issueOrder)));

    // Note: The confirmation dialog is not displayed when running tests
    final widget = state.widget as PurchaseOrderDetailWidget;

    await settle(tester, widget.order.holdOrder());
    expect(server.received("POST", "${orderUrl}hold/"), hasLength(1));

    await settle(tester, widget.order.reload());

    expect(labels(), isNot(contains(L10().holdOrder)));
    expect(labels(), contains(L10().issueOrder));

    // Ignored, as the order is already on hold
    await settle(tester, widget.order.holdOrder());
    expect(server.received("POST", "${orderUrl}hold/"), hasLength(1));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Hold action depends on order status", (tester) async {
    await connect(tester);

    bool canHold(int status) =>
        InvenTreePurchaseOrder.fromJson({"pk": 5, "status": status}).canHold;

    expect(canHold(PENDING), isTrue);
    expect(canHold(PLACED), isTrue);
    expect(canHold(ON_HOLD), isFalse);
    expect(canHold(COMPLETE), isFalse);

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Addresses are displayed", (tester) async {
    await connect(tester);
    await showOrder(tester);

    expect(find.text("1 Supplier St, AU"), findsOneWidget);
    expect(find.text("Internal One"), findsOneWidget);
    expect(find.text("2 Dock Rd, Hobart"), findsOneWidget);

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Existing values are retained", (tester) async {
    final server = await connect(tester);
    await openEditForm(tester);

    expect(find.text("Address 31"), findsOneWidget);
    expect(find.text("Address 32"), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, "USD");

    expect(
      await submit(tester, server),
      equals({
        "order_currency": "USD",
        "address": 31,
        "receiving_company": 3,
        "delivery_address": 32,
      }),
    );

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Default receiving company is not applied", (tester) async {
    order["receiving_company"] = null;
    order["delivery_address"] = null;

    final server = await connect(tester);
    await openEditForm(tester);

    expect(
      await submit(tester, server),
      containsPair("receiving_company", null),
    );

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Delivery address matches receiving company", (tester) async {
    final server = await connect(tester);
    await openEditForm(tester);

    final dropdowns = find.byWidgetPredicate((w) => w is DropdownSearch);
    expect(dropdowns, findsNWidgets(3));

    // Returns the company used to filter the delivery addresses
    Future<String?> openAddresses() async {
      await tester.tap(dropdowns.at(2));
      await waitUntil(
        tester,
        () => server.received("GET", "api/company/address/").isNotEmpty,
        reason: "addresses requested",
      );
      await idle(tester);

      final query = server.received("GET", "api/company/address/").last.query;

      return query["company"];
    }

    // Select a different receiving company
    await tester.tap(dropdowns.at(1));
    await waitUntil(
      tester,
      () => find.text("Internal Two").evaluate().isNotEmpty,
      reason: "companies displayed",
    );
    await idle(tester);

    expect(
      server.received("GET", "api/company/").last.query,
      containsPair("is_internal", "true"),
    );

    await tester.tap(find.text("Internal Two").last);
    await idle(tester);

    expect(await openAddresses(), equals("4"));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Available fields", (tester) async {
    await connect(tester, apiVersion: 557);

    final existing = InvenTreePurchaseOrder.fromJson({...order}).formFields();

    expect(existing.keys, containsAll(["order_currency", "address"]));
    expect(existing.keys, isNot(contains("receiving_company")));
    expect(existing.keys, isNot(contains("delivery_address")));

    // Addresses are not available until the order is created
    final created = InvenTreePurchaseOrder().formFields();

    expect(created.keys, contains("order_currency"));
    expect(created.keys, isNot(contains("address")));

    await disconnectInWidgetTest(tester);
  });
}
