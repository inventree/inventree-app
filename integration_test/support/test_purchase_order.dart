import "dart:io";

import "test_server.dart";

// One stock item, as the server has it
typedef ReceivedItem = ({
  String? part,
  double quantity,
  String? location,
  String batch,
});

/*
 * A placed purchase order with one line, made for one test.
 *
 * The description of the order is the marker of the test run.
 */
class TestPurchaseOrder {
  TestPurchaseOrder._(this._server, this.id, this.lineId, this.reference);

  final TestServer _server;

  final int id;
  final int lineId;
  final String reference;

  static Future<TestPurchaseOrder> create(
    TestServer server, {
    required String marker,
    required String sku,
    required double quantity,
  }) async {
    final supplierParts = await server.find("company/part/", "SKU", sku);

    if (supplierParts.isEmpty) {
      throw StateError("Precondition: no supplier part '${sku}' on the server");
    }

    final supplierPart = supplierParts.first;
    final order = await _createOrder(
      server,
      marker,
      supplierPart["supplier"] as int,
    );

    final int id = order["pk"] as int;

    final line = await server.create("order/po-line/", {
      "order": id,
      "part": supplierPart["pk"],
      "quantity": quantity,
    });

    await server.create("order/po/${id}/issue/", {});

    return TestPurchaseOrder._(
      server,
      id,
      line["pk"] as int,
      order["reference"] as String,
    );
  }

  static Future<Map<String, dynamic>> _createOrder(
    TestServer server,
    String marker,
    int supplier,
  ) async {
    // Someone else can take the suggested reference first: ask again
    for (int attempt = 1; ; attempt++) {
      final reference = await server.suggestedValue("order/po/", "reference");

      try {
        return await server.create("order/po/", {
          "reference": reference,
          "supplier": supplier,
          "description": marker,
        });
      } on HttpException catch (error) {
        if (attempt == 3 || !error.message.contains('"reference"')) rethrow;
      }
    }
  }

  // Quantity received so far, according to the order line
  Future<double?> receivedOnLine() async {
    final line = await _server.get("order/po-line/", lineId);
    return line?["received"] as double?;
  }

  // All stock items which came from this order, sorted by batch code
  Future<List<ReceivedItem>> receivedItems() async {
    final items = await _server.find("stock/", "purchase_order", "${id}");
    final List<ReceivedItem> received = [];

    for (final item in items) {
      final part = await _server.get("part/", item["part"] as int);

      final int? locationId = item["location"] as int?;
      final location = locationId == null
          ? null
          : await _server.get("stock/location/", locationId);

      received.add((
        part: part?["full_name"] as String?,
        quantity: item["quantity"] as double,
        location: location?["pathstring"] as String?,
        batch: "${item["batch"]}",
      ));
    }

    return received..sort((a, b) => a.batch.compareTo(b.batch));
  }

  /*
   * Delete everything with this marker: received stock items, then the order.
   *
   * Looks everything up again, so it also works if create() failed halfway. Finds
   * the items by their batch code too, in case the app lost the link to the order.
   * Tries every record before it reports a failure.
   */
  static Future<String> deleteAll(TestServer server, String marker) async {
    final orderIds = [
      for (final order in await server.search("order/po/", marker))
        if (order["description"] == marker) order["pk"] as int,
    ];

    final itemIds = {
      for (final item in await server.search("stock/", marker))
        if ("${item["batch"]}".startsWith(marker)) item["pk"] as int,
      for (final id in orderIds)
        for (final item in await server.find(
          "stock/",
          "purchase_order",
          "${id}",
        ))
          item["pk"] as int,
    };

    final List<String> deleted = [];
    final List<String> failed = [];

    for (final (path, id) in [
      for (final id in itemIds) ("stock/", id),
      for (final id in orderIds) ("order/po/", id),
    ]) {
      try {
        await server.delete(path, id);
        await server.waitUntilGone(path, id);
        deleted.add("${path}${id}");
      } on Exception catch (error) {
        failed.add("${path}${id}: ${error}");
      }
    }

    final result = "${deleted.length} deleted ${deleted}";

    if (failed.isNotEmpty) {
      throw HttpException("${result}, NOT deleted: ${failed}");
    }

    return result;
  }

  Future<bool> exists() => _server.exists("order/po/", id);
}
