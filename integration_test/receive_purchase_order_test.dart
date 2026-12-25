import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:integration_test/integration_test.dart";

import "robots/purchase_order_robot.dart";
import "robots/search_robot.dart";
import "robots/server_robot.dart";
import "support/screen.dart";
import "support/test_purchase_order.dart";
import "support/test_server.dart";

// The supplier's number for the part is the same as its name
const String partName = "1551ABK";

const String firstLocation = "Electronics Lab/Parts Bins";
const String secondLocation = "Electronics Lab/Loose Parts";

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    "a purchase order received in two parts is complete after a new login",
    (tester) async {
      final screen = Screen(tester);
      final serverRobot = ServerRobot(screen);
      final searchRobot = SearchRobot(screen);
      final orderRobot = PurchaseOrderRobot(screen);
      final testServer = TestServer();

      final marker = "e2e-receive-${DateTime.now().millisecondsSinceEpoch}";

      final ReceivedItem firstItem = (
        part: partName,
        quantity: 4.5,
        location: firstLocation,
        batch: "${marker}-1",
      );
      final ReceivedItem secondItem = (
        part: partName,
        quantity: 5.5,
        location: secondLocation,
        batch: "${marker}-2",
      );

      TestPurchaseOrder? created;
      bool passed = false;

      try {
        final order = created = await TestPurchaseOrder.create(
          testServer,
          marker: marker,
          sku: partName,
          quantity: 10,
        );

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
        await searchRobot.search(marker);
        await searchRobot.expectResultCount("Purchase Orders", 1);
        await searchRobot.openResults("Purchase Orders");
        await orderRobot.openOrder(order.reference);
        await orderRobot.expectOrder(
          reference: order.reference,
          description: marker,
          status: "Placed",
        );
        await orderRobot.expectCompletedLines("0 / 1");

        // 3
        await orderRobot.openLine(partName);
        await orderRobot.openReceiveForm();
        orderRobot.expectQuantityStartsAt("10");
        await orderRobot.fillReceipt(
          quantity: "4.5",
          location: firstLocation,
          batch: firstItem.batch,
        );
        await orderRobot.saveReceipt();
        await orderRobot.expectReceived("4.5 / 10", canReceiveMore: true);

        expect(await order.receivedItems(), [firstItem]);
        expect(await order.receivedOnLine(), 4.5);

        // 4
        await orderRobot.openReceiveForm();
        orderRobot.expectQuantityStartsAt("5.5");
        await orderRobot.fillReceipt(
          location: secondLocation,
          batch: secondItem.batch,
        );
        await orderRobot.saveReceipt();
        await orderRobot.expectReceived("10 / 10", canReceiveMore: false);

        expect(await order.receivedItems(), [firstItem, secondItem]);
        expect(await order.receivedOnLine(), 10);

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
        await searchRobot.openResults("Purchase Orders");
        await orderRobot.openOrder(order.reference);
        await orderRobot.expectCompletedLines("1 / 1");
        await orderRobot.openReceivedItems();
        await orderRobot.expectReceivedItems(partName, [
          (quantity: "4.5", location: firstLocation),
          (quantity: "5.5", location: secondLocation),
        ]);

        passed = true;
      } finally {
        try {
          final result = await TestPurchaseOrder.deleteAll(testServer, marker);
          debugPrint("Cleanup: ${result}");

          // The order is found by its description, which others can change
          if (created != null && await created.exists()) {
            throw StateError("order/po/${created.id} is still on the server");
          }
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
