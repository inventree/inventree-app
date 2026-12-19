import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/api_form.dart";
import "package:inventree/widget/part/part_detail.dart";
import "package:inventree/widget/part/part_list.dart";
import "package:inventree/widget/stock/stock_detail.dart";
import "package:inventree/widget/stock/stock_list.dart";

import "../support/screen.dart";

// Part page, stock item list, stock item page and their forms
class StockRobot {
  StockRobot(this.screen);

  final Screen screen;

  // From the list of found parts
  Future<void> openPart(String name) async {
    await screen.tap(screen.row(PartList, name), "part '${name}' in the list");
  }

  // From the list of found stock items
  Future<void> openItem(String partName) async {
    await screen.tap(
      screen.row(StockItemList, partName),
      "one stock item of '${partName}' in the list",
    );
  }

  // From the part page
  Future<void> openNewItemForm() async {
    await _openAction(PartDetailWidget, "New Stock Item");
    await screen.waitForOne(
      screen.field("Batch Code"),
      "the form for a new stock item",
    );
  }

  Future<void> fillNewItem({
    required String quantity,
    required String batch,
  }) async {
    await screen.enter("Stock Quantity", quantity);
    await screen.enter("Batch Code", batch);
  }

  Future<void> saveNewItem() => _save(TablerIcons.device_floppy);

  // From the stock item page
  Future<void> openCountForm() async {
    await _openAction(StockDetailWidget, "Count Stock");
    await screen.waitForOne(screen.field("Notes"), "the form for a count");
  }

  Future<void> fillCount({
    required String quantity,
    required String note,
  }) async {
    await screen.enter(_countQuantityLabel(), quantity);
    await screen.enter("Notes", note);
  }

  Future<void> saveCount() => _save(TablerIcons.clipboard_check);

  // For the cleanup only, see shownItemId()
  int shownPartId() => screen.tester
      .widget<PartDetailWidget>(find.byType(PartDetailWidget))
      .part
      .pk;

  // ID of the item on the page, for the cleanup only: not proof of anything
  int? shownItemId() {
    final pages = screen.tester.widgetList<StockDetailWidget>(
      find.byType(StockDetailWidget),
    );
    return pages.length == 1 ? pages.single.item.pk : null;
  }

  Future<void> expectPart(String name, String description) async {
    await screen.waitFor(
      "a part page with '${name}' and '${description}'",
      () =>
          screen.rowTexts(PartDetailWidget, name)?.contains(description) ??
          false,
    );
  }

  Future<void> expectItem({
    required String quantity,
    required String batch,
    required bool counted,
  }) async {
    String shown() =>
        "Quantity ${screen.rowTexts(StockDetailWidget, "Quantity")}, "
        "Batch Code ${screen.rowTexts(StockDetailWidget, "Batch Code")}, "
        "Last Stocktake ${screen.rowTexts(StockDetailWidget, "Last Stocktake")}";

    bool matches() {
      final date = screen.rowTexts(StockDetailWidget, "Last Stocktake");

      return screen.rowTexts(StockDetailWidget, "Quantity")?.join() ==
              quantity &&
          screen.rowTexts(StockDetailWidget, "Batch Code")?.join() == batch &&
          (counted ? date != null && date.join().isNotEmpty : date == null);
    }

    try {
      await screen.waitFor("a stock item page", matches);
    } on TestFailure {
      fail(
        "Expected Quantity [${quantity}], Batch Code [${batch}], Last Stocktake "
        "${counted ? "[a date]" : "null"}, but it shows: ${shown()}. "
        "All texts: ${screen.visibleTexts()}",
      );
    }
  }

  void expectCountStartsAt(String quantity) {
    expect(
      screen.fieldValue(_countQuantityLabel()),
      quantity,
      reason: "Expected the count form to start at the current quantity",
    );
  }

  Future<void> expectSingleItemInList(String partName, String quantity) async {
    await screen.waitFor(
      "a list with one stock item, '${partName}' with '${quantity}'",
      () =>
          (screen
                  .rowTexts(StockItemList, "Stock Items")
                  ?.contains("Results: 1") ??
              false) &&
          (screen.rowTexts(StockItemList, partName)?.contains(quantity) ??
              false),
    );
  }

  // The label comes from the server, so look for the only other field
  String _countQuantityLabel() {
    final labels = screen.tester
        .widgetList<TextField>(
          find.descendant(
            of: find.byType(APIFormWidget),
            matching: find.byType(TextField),
          ),
        )
        .map((field) => field.decoration?.labelText ?? "")
        .where((label) => label != "Notes")
        .toList();

    expect(
      labels,
      hasLength(1),
      reason: "Expected one field besides Notes in the count form",
    );

    return labels.single;
  }

  Future<void> _openAction(Type page, String label) async {
    await screen.tap(
      find.descendant(
        of: find.byType(page),
        matching: find.byIcon(Icons.more_horiz),
      ),
      "the '...' button",
    );
    await screen.tap(find.text(label), "'${label}' in the menu");
  }

  Future<void> _save(IconData icon) async {
    await screen.tap(
      find.descendant(
        of: find.byType(APIFormWidget),
        matching: find.widgetWithIcon(IconButton, icon),
      ),
      "the save button of the form",
    );
  }
}
