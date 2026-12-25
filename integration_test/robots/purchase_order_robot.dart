import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api_form.dart";
import "package:inventree/widget/order/po_line_detail.dart";
import "package:inventree/widget/order/po_line_list.dart";
import "package:inventree/widget/order/purchase_order_detail.dart";
import "package:inventree/widget/order/purchase_order_list.dart";
import "package:inventree/widget/stock/stock_list.dart";

import "../support/screen.dart";

// Purchase order list, order page, line page and the form to receive a line
class PurchaseOrderRobot {
  PurchaseOrderRobot(this.screen);

  final Screen screen;

  static const String _receive = "Receive Item";

  // The form field, not the list which opens from it
  Finder get _location => find.descendant(
    of: find.byType(APIFormWidget),
    matching: find.byWidgetPredicate((widget) {
      if (widget is! InputDecorator) return false;

      final String? text = widget.decoration.labelText;
      return text == "Location" || text == "Location*";
    }, description: "the field 'Location'"),
  );

  // From the list of found orders
  Future<void> openOrder(String reference) async {
    await screen.tap(
      screen.row(PurchaseOrderListWidget, reference),
      "order '${reference}' in the list",
    );
  }

  // From the order page
  Future<void> openLine(String sku) async {
    await _openTab("Line Items");
    await screen.tap(
      screen.row(PaginatedPOLineList, sku),
      "line '${sku}' of the order",
    );
  }

  // From the order page
  Future<void> openReceivedItems() => _openTab("Received");

  // From the line page
  Future<void> openReceiveForm() async {
    await screen.openAction(POLineDetailWidget, _receive);
    await screen.waitForOne(_location, "the form to receive a line");
  }

  Future<void> fillReceipt({
    String? quantity,
    required String location,
    required String batch,
  }) async {
    if (quantity != null) await screen.enter("Quantity", quantity);

    await screen.enter("Batch Code", batch);
    await _chooseLocation(location);
  }

  Future<void> saveReceipt() => screen.saveForm(TablerIcons.transition_right);

  Future<void> expectOrder({
    required String reference,
    required String description,
    required String status,
  }) async {
    await screen.waitFor(
      "an order page with '${reference}', '${description}' and '${status}'",
      () {
        final texts = screen.rowTexts(PurchaseOrderDetailWidget, reference);
        return texts != null &&
            texts.contains(description) &&
            texts.contains(status);
      },
    );
  }

  // Progress on the order page, e.g. "0 / 1": lines received completely, of all lines
  Future<void> expectCompletedLines(String progress) async {
    await screen.waitFor(
      "'Line Items: ${progress}' on the order page",
      () =>
          screen.isLoaded(PurchaseOrderDetailWidget) &&
          screen
                  .rowTexts(PurchaseOrderDetailWidget, "Line Items")
                  ?.join()
                  .replaceAll(RegExp(r"\s+"), " ") ==
              progress,
    );
  }

  // Progress on the line page, e.g. "4.5 / 10": quantity received, of the quantity ordered
  Future<void> expectReceived(
    String progress, {
    required bool canReceiveMore,
  }) async {
    await screen.waitFor(
      "'Received: ${progress}' on the line page, "
      "${canReceiveMore ? "with" : "without"} the '...' button",
      () =>
          screen.rowTexts(POLineDetailWidget, "Received")?.join() == progress &&
          screen.actionMenu(POLineDetailWidget).evaluate().length ==
              (canReceiveMore ? 1 : 0),
    );
  }

  void expectQuantityStartsAt(String quantity) {
    expect(
      screen.fieldValue("Quantity"),
      quantity,
      reason: "Expected the form to start at the quantity still missing",
    );
  }

  // The list of received stock items: exactly these, in any order
  Future<void> expectReceivedItems(
    String partName,
    List<({String quantity, String location})> items,
  ) async {
    final expected = [
      for (final item in items) "${item.location}: ${item.quantity}",
    ]..sort();

    List<String> shown() => [
      for (final texts in screen.allRowTexts(PaginatedStockItemList, partName))
        texts.join(": "),
    ]..sort();

    await screen.waitFor(
      "the received items ${expected}",
      () =>
          (screen
                  .rowTexts(PaginatedStockItemList, "Stock Items")
                  ?.contains("Results: ${items.length}") ??
              false) &&
          shown().join("\n") == expected.join("\n"),
    );
  }

  Future<void> _openTab(String label) async {
    await screen.tap(find.widgetWithText(Tab, label), "the tab '${label}'");
  }

  Future<void> _chooseLocation(String path) async {
    await screen.tester.ensureVisible(_location);
    await screen.tap(_location, "the field 'Location'");

    // The list shows only the first 25 locations, so search for this one
    final search = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await screen.waitForOne(search, "the search field for locations");
    await screen.tester.enterText(search, path.split("/").last);

    await screen.tap(
      // Not the ListTile: the list ignores taps on it, and takes them around it
      find.widgetWithText(InkWell, path),
      "'${path}' in the list of locations",
    );
    await screen.waitForOne(
      find.descendant(of: _location, matching: find.text(path)),
      "'${path}' in the field 'Location'",
    );
  }
}
