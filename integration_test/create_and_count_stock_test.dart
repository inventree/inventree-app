import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:integration_test/integration_test.dart";

import "robots/search_robot.dart";
import "robots/server_robot.dart";
import "robots/stock_robot.dart";
import "support/screen.dart";
import "support/test_server.dart";

const String partName = "1551ABK";
const String partDescription = "Small plastic enclosure, black";

// Value of "event_type" for a count. The label depends on the language
const int eventStockCounted = 10;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    "a counted quantity is still there after a new login",
    (tester) async {
      final screen = Screen(tester);
      final serverRobot = ServerRobot(screen);
      final searchRobot = SearchRobot(screen);
      final stockRobot = StockRobot(screen);
      final testServer = TestServer();

      final marker = "e2e-count-${DateTime.now().millisecondsSinceEpoch}";
      final note = "note ${marker}";

      // For the cleanup, in case the app saves the item without the marker
      int? partId;
      Set<int>? idsBefore;
      int? shownId;

      bool passed = false;

      try {
        // 1
        await screen.startApp();
        await serverRobot.closeReleaseNotes();
        serverRobot.expectNotConnected();
        await serverRobot.openServerList();
        await serverRobot.addServer();
        await serverRobot.selectServer();
        await serverRobot.login(e2eUsername, e2ePassword);
        await serverRobot.expectConnectedHome();

        // 2
        await searchRobot.search(partName);
        await searchRobot.openResults("Parts");
        await stockRobot.openPart(partName);
        await stockRobot.expectPart(partName, partDescription);

        partId = stockRobot.shownPartId();

        // 3
        await stockRobot.openNewItemForm();
        await stockRobot.fillNewItem(quantity: "7.5", batch: marker);
        idsBefore = await _stockIds(testServer, partId);
        await stockRobot.saveNewItem();
        await screen.waitFor("the page of the new stock item", () {
          shownId = stockRobot.shownItemId();
          return shownId != null;
        });
        await stockRobot.expectItem(
          quantity: "7.5",
          batch: marker,
          counted: false,
        );

        final created = await testServer.find("stock/", "batch", marker);
        expect(created, hasLength(1), reason: "Items with batch ${marker}");
        expect(created.single["quantity"], 7.5);
        expect(created.single["stocktake_date"], isNull);

        final part = await testServer.get(
          "part/",
          created.single["part"] as int,
        );
        expect(part?["full_name"], partName);

        final int itemId = created.single["pk"] as int;

        // 4
        await stockRobot.openCountForm();
        stockRobot.expectCountStartsAt("7.5");
        await stockRobot.fillCount(quantity: "12.25", note: note);
        await stockRobot.saveCount();
        await stockRobot.expectItem(
          quantity: "12.25",
          batch: marker,
          counted: true,
        );

        final counted = await testServer.get("stock/", itemId);
        expect(counted?["quantity"], 12.25);

        final counts = (await testServer.history(
          "stock.stockitem",
          itemId,
        )).where((entry) => entry["event_type"] == eventStockCounted).toList();
        expect(counts, hasLength(1), reason: "'Stock counted' in the history");
        expect(counts.single["notes"], note);

        final change = (counts.single["changes"] as Map)["quantity"] as List;
        expect(change.map((value) => double.parse("${value}")), [7.5, 12.25]);

        // 5
        await serverRobot.goHome();
        await serverRobot.openServerList();
        await serverRobot.logout();
        await serverRobot.selectServer();
        await serverRobot.expectPasswordRequired();

        // 6
        await serverRobot.login(e2eUsername, e2ePassword);
        await serverRobot.expectConnectedHome();
        await searchRobot.search(marker);
        await searchRobot.expectResultCount("Stock Items", 1);
        await searchRobot.openResults("Stock Items");
        await stockRobot.expectSingleItemInList(partName, "12.25");
        await stockRobot.openItem(partName);
        await stockRobot.expectItem(
          quantity: "12.25",
          batch: marker,
          counted: true,
        );

        passed = true;
      } finally {
        try {
          await _cleanUp(testServer, marker, partId, idsBefore, shownId);
        } catch (error) {
          debugPrint("Cleanup: FAILED for ${marker}: ${error}");

          // Don't hide the original error
          if (passed) rethrow;
        } finally {
          testServer.close();
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

// IDs of all stock items of the part
Future<Set<int>> _stockIds(TestServer testServer, int partId) async {
  final items = await testServer.find("stock/", "part", "${partId}");
  return {for (final item in items) item["pk"] as int};
}

/*
 * Delete every stock item with this run's marker.
 *
 * If the app saved its item without the marker, delete that one too - but only
 * if it did not exist before the save. Everything else belongs to someone else.
 */
Future<void> _cleanUp(
  TestServer testServer,
  String marker,
  int? partId,
  Set<int>? idsBefore,
  int? shownId,
) async {
  final found = await testServer.find("stock/", "batch", marker);
  final ids = {for (final item in found) item["pk"] as int};

  if (shownId != null && idsBefore != null && !idsBefore.contains(shownId)) {
    ids.add(shownId);
  }

  for (final id in ids) {
    await testServer.delete("stock/", id);
    await testServer.waitUntilGone("stock/", id);
  }

  debugPrint("Cleanup: ${ids.length} deleted ${ids.toList()}");

  // Saved without the marker, and never shown? It may also be someone else's
  if (ids.isEmpty && partId != null && idsBefore != null) {
    final added = (await _stockIds(testServer, partId)).difference(idsBefore);

    if (added.isNotEmpty) {
      debugPrint(
        "Cleanup: NOT deleted, maybe from this run: ${added.toList()}",
      );
    }
  }
}
