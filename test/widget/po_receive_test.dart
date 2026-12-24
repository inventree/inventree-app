/*
 * Widget tests for receiving purchase order line items (regression tests for M3).
 *
 * Uses an in-process fake server (see fake_server.dart).
 */

import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api.dart";
import "package:inventree/auth/auth_manager.dart";
import "package:inventree/auth/auth_method.dart";
import "package:inventree/inventree/purchase_order.dart";
import "package:inventree/user_profile.dart";

import "../fake_server.dart";
import "../setup.dart";
import "harness.dart";

const String profileName = "PO Receive Widget Test";

const String receiveUrl = "api/order/po/5/receive/";

UserProfileDBManager get manager => UserProfileDBManager();

// Form metadata, matching PurchaseOrderLineItemReceiveSerializer
Map<String, dynamic> receiveOptions({required bool projectCode}) => {
  "actions": {
    "POST": {
      "items": {
        "type": "field",
        "child": {
          "children": {
            "line_item": {"type": "integer", "required": true},
            "quantity": {
              "type": "decimal",
              "label": "Quantity",
              "required": true,
            },
            "status": {
              "type": "choice",
              "label": "Status",
              "default": 10,
              "choices": [
                {"value": 10, "display_name": "OK"},
              ],
            },
            "batch_code": {
              "type": "string",
              "label": "Batch Code",
              "default": "",
            },
            "serial_numbers": {
              "type": "string",
              "label": "Serial Numbers",
              "default": "",
            },
            "expiry_date": {"type": "date", "label": "Expiry Date"},
            "packaging": {
              "type": "string",
              "label": "Packaging",
              "default": "",
            },
            "note": {"type": "string", "label": "Note", "default": ""},
            "barcode": {"type": "string", "label": "Barcode", "default": ""},
            if (projectCode)
              "project_code": {
                "type": "related field",
                "label": "Project Code",
                "model": "projectcode",
                "api_url": "/api/project-code/",
              },
          },
        },
      },
      "location": {
        "type": "related field",
        "label": "Location",
        "model": "stocklocation",
        "api_url": "/api/stock/location/",
      },
    },
  },
};

InvenTreePOLineItem lineItem({bool trackable = true, int? projectCode}) =>
    InvenTreePOLineItem.fromJson({
      "pk": 7,
      "order": 5,
      "quantity": 3,
      "received": 1,
      "project_code": projectCode,
      "part_detail": {"pk": 11, "name": "Widget", "trackable": trackable},
      "order_detail": {"pk": 5, "reference": "PO-0005", "project_code": 21},
    });

void main() {
  setupTestEnv();
  mockSharedPreferences();

  // Connect to a fake server with the given API version and settings
  Future<FakeInvenTreeServer> connect(
    WidgetTester tester, {
    int apiVersion = 607,
    bool expiry = true,
    bool projectCodes = true,
  }) async {
    final server = (await tester.runAsync(
      () => FakeInvenTreeServer.start(apiVersion: apiVersion),
    ))!;

    addTearDown(server.close);

    final Map<String, bool> settings = {
      "STOCK_ENABLE_EXPIRY": expiry,
      "PROJECT_CODES_ENABLED": projectCodes,
    };

    for (final entry in settings.entries) {
      server.always(
        "GET",
        "api/settings/global/${entry.key}/",
        (_) => FakeResponse(
          200,
          body: {"pk": 1, "key": entry.key, "value": entry.value.toString()},
        ),
      );
    }

    server.always(
      "OPTIONS",
      receiveUrl,
      (_) => FakeResponse(
        200,
        body: receiveOptions(projectCode: apiVersion >= 595),
      ),
    );

    server.always(
      "GET",
      "api/part/11/serial-numbers/",
      (_) => FakeResponse(200, body: {"latest": "41", "next": "42"}),
    );

    for (final int pk in [21, 22]) {
      server.always(
        "GET",
        "api/project-code/${pk}/",
        (_) => FakeResponse(
          200,
          body: {"pk": pk, "code": "PRJ-${pk}", "description": ""},
        ),
      );
    }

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

  // Open the "receive" form for the provided line item
  Future<void> openForm(WidgetTester tester, InvenTreePOLineItem line) async {
    const Key home = Key("home");

    await pumpScreen(tester, const Scaffold(key: home));
    line.receive(tester.element(find.byKey(home)));

    await waitUntil(
      tester,
      () => find.byIcon(TablerIcons.transition_right).evaluate().isNotEmpty,
      reason: "receive form displayed",
    );
    await idle(tester);
  }

  // Submit the form, and return the item data received by the server
  Future<Map<String, dynamic>> submit(
    WidgetTester tester,
    FakeInvenTreeServer server,
  ) async {
    await tester.tap(find.byIcon(TablerIcons.transition_right));
    await waitUntil(
      tester,
      () => server.received("POST", receiveUrl).isNotEmpty,
      reason: "form submitted",
    );
    await idle(tester);

    final items =
        server.received("POST", receiveUrl).single.json["items"] as List;

    return items.single as Map<String, dynamic>;
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets("Entered values are submitted", (tester) async {
    final server = await connect(tester);
    await openForm(tester, lineItem());

    // The next serial number is a hint only
    expect(find.text("42"), findsOneWidget);
    expect(find.text("Expiry Date"), findsOneWidget);
    expect(find.text("PRJ-21"), findsOneWidget);

    await tester.enterText(field("Serial Numbers"), "42-43");
    await tester.enterText(field("Packaging"), "Reel");
    await tester.enterText(field("Note"), "Box damaged");

    final item = await submit(tester, server);

    expect(item["line_item"], equals(7));
    expect(item["quantity"].toString(), equals("2"));
    expect(item["serial_numbers"], equals("42-43"));
    expect(item["packaging"], equals("Reel"));
    expect(item["note"], equals("Box damaged"));
    expect(item["project_code"], equals(21));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Fields are optional", (tester) async {
    final server = await connect(tester);
    await openForm(tester, lineItem(projectCode: 22));

    final item = await submit(tester, server);

    // The server rejects null values for text fields
    expect(item["serial_numbers"], equals(""));
    expect(item["batch_code"], equals(""));
    expect(item["packaging"], equals(""));
    expect(item["note"], equals(""));

    expect(item, containsPair("expiry_date", null));

    // Line item project code takes priority over the order
    expect(item["project_code"], equals(22));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Irrelevant fields are not displayed", (tester) async {
    final server = await connect(tester, expiry: false, projectCodes: false);
    await openForm(tester, lineItem(trackable: false));

    final item = await submit(tester, server);

    expect(item.keys, isNot(contains("serial_numbers")));
    expect(item.keys, isNot(contains("expiry_date")));
    expect(item.keys, isNot(contains("project_code")));
    expect(item.keys, containsAll(["packaging", "note"]));

    expect(server.received("GET", "api/part/11/serial-numbers/"), isEmpty);

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Project code requires API v595", (tester) async {
    final server = await connect(tester, apiVersion: 594);
    await openForm(tester, lineItem());

    final item = await submit(tester, server);

    expect(item.keys, isNot(contains("project_code")));
    expect(item.keys, contains("serial_numbers"));

    await disconnectInWidgetTest(tester);
  });

  testWidgets("Serial number errors are displayed", (tester) async {
    final server = await connect(tester);

    server.always(
      "POST",
      receiveUrl,
      (_) => FakeResponse(
        400,
        body: {
          "items": [
            {
              "serial_numbers": ["Serial numbers already exist"],
            },
          ],
        },
      ),
    );

    await openForm(tester, lineItem());
    await tester.enterText(field("Serial Numbers"), "1-2");
    await submit(tester, server);

    expect(find.text("Serial numbers already exist"), findsOneWidget);

    await disconnectInWidgetTest(tester);
  });
}
