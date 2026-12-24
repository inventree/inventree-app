import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:inventree/helpers.dart";
import "package:inventree/inventree/company.dart";
import "package:inventree/inventree/model.dart";
import "package:inventree/inventree/orders.dart";
import "package:inventree/inventree/part.dart";
import "package:inventree/widget/order/extra_line_detail.dart";
import "package:inventree/widget/order/purchase_order_detail.dart";
import "package:inventree/widget/progress.dart";

import "package:inventree/api_form.dart";
import "package:inventree/l10.dart";

/*
 * Custom form handler for editing a PurchaseOrder.
 * The available delivery addresses depend on the selected receiving company.
 */
class PurchaseOrderFormState extends APIFormWidgetState {
  @override
  void onValueChanged(String field, dynamic value) {
    if (field == "receiving_company") {
      for (final formField in widget.fields) {
        if (formField.name == "delivery_address") {
          formField.data["filters"] = {if (value != null) "company": value};
        }
      }
    }

    super.onValueChanged(field, value);
  }
}

/*
 * Class representing an individual PurchaseOrder instance
 */
class InvenTreePurchaseOrder extends InvenTreeOrder {
  InvenTreePurchaseOrder() : super();

  InvenTreePurchaseOrder.fromJson(Map<String, dynamic> json)
    : super.fromJson(json);

  @override
  InvenTreeModel createFromJson(Map<String, dynamic> json) =>
      InvenTreePurchaseOrder.fromJson(json);

  @override
  String get URL => "order/po/";

  @override
  Future<Object?> goToDetailPage(BuildContext context) async {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PurchaseOrderDetailWidget(this)),
    );
  }

  static const String MODEL_TYPE = "purchaseorder";

  @override
  List<String> get rolesRequired => ["purchase_order"];

  String get receive_url => "${url}receive/";

  @override
  Map<String, Map<String, dynamic>> formFields() {
    Map<String, Map<String, dynamic>> fields = {
      "reference": {},
      "supplier": {
        "filters": {"is_supplier": true},
      },
      "supplier_reference": {},
      "description": {},
      "order_currency": {},
      "project_code": {},
      "destination": {},
      "start_date": {},
      "target_date": {},
      "link": {},
      "responsible": {},
      "contact": {
        "filters": {"company": supplierId},
      },
    };

    // Addresses can only be selected once the order has been created,
    // as the available options depend on the associated companies
    if (pk > 0) {
      fields["address"] = {
        "filters": {"company": supplierId},
      };

      if (api.supportsPurchaseOrderDeliveryAddress) {
        fields["receiving_company"] = {
          "filters": {"is_internal": true},
          // Ignore the default value provided by the server (for new orders),
          // otherwise it would be applied when editing an order without one
          "default": null,
        };
        fields["delivery_address"] = {
          "filters": {
            if (receivingCompanyId > 0) "company": receivingCompanyId,
          },
        };
      }
    }

    return fields;
  }

  @override
  Map<String, String> defaultFilters() {
    return {"supplier_detail": "true"};
  }

  int get supplierId => getInt("supplier");

  InvenTreeCompany? get supplier {
    dynamic supplier_detail = jsondata["supplier_detail"];

    if (supplier_detail == null) {
      return null;
    } else {
      return InvenTreeCompany.fromJson(supplier_detail as Map<String, dynamic>);
    }
  }

  String get supplierReference => getString("supplier_reference");

  int get destinationId => getInt("destination");

  int get receivingCompanyId => getInt("receiving_company");

  // Address of the supplier
  String get supplierAddress =>
      InvenTreeAddress.fromJson(getMap("address_detail")).fullAddress;

  // Address to which the goods are delivered
  String get deliveryAddress =>
      InvenTreeAddress.fromJson(getMap("delivery_address_detail")).fullAddress;

  bool get isOpen => api.PurchaseOrderStatus.isNameIn(logicalStatus, [
    "PENDING",
    "PLACED",
    "ON_HOLD",
  ]);

  bool get isPending =>
      api.PurchaseOrderStatus.isNameIn(logicalStatus, ["PENDING", "ON_HOLD"]);

  bool get isPlaced =>
      api.PurchaseOrderStatus.isNameIn(logicalStatus, ["PLACED"]);

  // Can this order be placed on hold?
  bool get canHold =>
      api.PurchaseOrderStatus.isNameIn(logicalStatus, ["PENDING", "PLACED"]);

  bool get isFailed => api.PurchaseOrderStatus.isNameIn(logicalStatus, [
    "CANCELLED",
    "LOST",
    "RETURNED",
  ]);

  Future<List<InvenTreePOLineItem>> getLineItems() async {
    final results = await InvenTreePOLineItem().list(
      filters: {"order": "${pk}"},
    );

    List<InvenTreePOLineItem> items = [];

    for (var result in results) {
      if (result is InvenTreePOLineItem) {
        items.add(result);
      }
    }

    return items;
  }

  /// Mark this order as "placed" / "issued"
  Future<void> issueOrder() async {
    // Order can only be placed when the order is 'pending'
    if (!isPending) {
      return;
    }

    showLoadingOverlay();
    await api.post("${url}issue/", expectedStatusCode: 201);
    hideLoadingOverlay();
  }

  /// Place this order on hold
  Future<void> holdOrder() async {
    if (!canHold) {
      return;
    }

    showLoadingOverlay();
    await api.post("${url}hold/", expectedStatusCode: 201);
    hideLoadingOverlay();
  }

  /// Mark this order as "cancelled"
  Future<void> cancelOrder() async {
    if (!isOpen) {
      return;
    }

    showLoadingOverlay();
    await api.post("${url}cancel/", expectedStatusCode: 201);
    hideLoadingOverlay();
  }
}

class InvenTreePOLineItem extends InvenTreeOrderLine {
  InvenTreePOLineItem() : super();

  InvenTreePOLineItem.fromJson(Map<String, dynamic> json)
    : super.fromJson(json);

  @override
  InvenTreeModel createFromJson(Map<String, dynamic> json) =>
      InvenTreePOLineItem.fromJson(json);

  @override
  String get URL => "order/po-line/";

  @override
  List<String> get rolesRequired => ["purchase_order"];

  @override
  Map<String, Map<String, dynamic>> formFields() {
    return {
      "part": {
        // We cannot edit the supplier part field here
        "hidden": true,
      },
      "order": {
        // We cannot edit the order field here
        "hidden": true,
      },
      "reference": {},
      "quantity": {},
      "purchase_price": {},
      "purchase_price_currency": {},
      "destination": {},
      "notes": {},
      "link": {},
    };
  }

  @override
  Map<String, String> defaultFilters() {
    return {"part_detail": "true", "order_detail": "true"};
  }

  double get received => getDouble("received");

  bool get isComplete => received >= quantity;

  double get progressRatio {
    if (quantity <= 0 || received <= 0) {
      return 0;
    }

    return received / quantity;
  }

  String get progressString =>
      simpleNumberString(received) + " / " + simpleNumberString(quantity);

  double get outstanding => quantity - received;

  int get supplierPartId => getInt("part");

  InvenTreeSupplierPart? get supplierPart {
    dynamic detail = jsondata["supplier_part_detail"];

    if (detail == null) {
      return null;
    } else {
      return InvenTreeSupplierPart.fromJson(detail as Map<String, dynamic>);
    }
  }

  InvenTreePurchaseOrder? get purchaseOrder {
    dynamic detail = jsondata["order_detail"];

    if (detail == null) {
      return null;
    } else {
      return InvenTreePurchaseOrder.fromJson(detail as Map<String, dynamic>);
    }
  }

  String get SKU => getString("SKU", subKey: "supplier_part_detail");

  double get purchasePrice => getDouble("purchase_price");

  String get purchasePriceCurrency => getString("purchase_price_currency");

  int get destinationId => getInt("destination");

  Map<String, dynamic> get orderDetail => getMap("order_detail");

  Map<String, dynamic> get destinationDetail => getMap("destination_detail");

  /*
   * Construct the set of form fields for receiving this line item into stock.
   *
   * Some fields are only displayed if they are relevant to the part,
   * or enabled (and supported) by the server.
   */
  Future<Map<String, Map<String, dynamic>>> receiveFormFields({
    int? destination,
    double? quantity,
    String? barcode,
  }) async {
    final InvenTreePart? internalPart = part;
    final bool trackable = internalPart?.isTrackable ?? false;

    final bool expiryEnabled = await api.getGlobalBooleanSetting(
      "STOCK_ENABLE_EXPIRY",
    );

    final bool projectCodesEnabled =
        api.supportsReceiveProjectCode &&
        await api.getGlobalBooleanSetting(
          "PROJECT_CODES_ENABLED",
          backup: true,
        );

    // Next available serial number. This is only displayed as a hint,
    // as entering serial numbers is optional when receiving items
    String nextSerial = "";

    if (internalPart != null && trackable) {
      final response = await api.get(
        internalPart.serialNumbersUrl,
        expectedStatusCode: null,
      );

      if (response.successful() && response.data is Map) {
        nextSerial = (response.data["next"] ?? "").toString();
      }
    }

    return {
      "line_item": {
        "parent": "items",
        "nested": true,
        "hidden": true,
        "value": pk,
      },
      "quantity": {
        "parent": "items",
        "nested": true,
        "value": quantity ?? outstanding,
      },
      "location": {
        if (destination != null && destination > 0) "value": destination,
      },
      "status": {"parent": "items", "nested": true},
      "batch_code": {"parent": "items", "nested": true},
      if (trackable)
        "serial_numbers": {
          "parent": "items",
          "nested": true,
          if (nextSerial.isNotEmpty) "placeholder": nextSerial,
        },
      if (expiryEnabled) "expiry_date": {"parent": "items", "nested": true},
      "packaging": {"parent": "items", "nested": true},
      // The server only applies the default project code if none is submitted,
      // so the same default (line item, then order) must be provided here
      if (projectCodesEnabled)
        "project_code": {
          "parent": "items",
          "nested": true,
          "value": jsondata["project_code"] ?? orderDetail["project_code"],
        },
      "note": {"parent": "items", "nested": true},
      "barcode": {
        "parent": "items",
        "nested": true,
        "type": "barcode",
        "label": L10().barcodeAssign,
        "value": barcode,
        "required": false,
      },
    };
  }

  // Receive this line item into stock
  Future<void> receive(
    BuildContext context, {
    int? destination,
    double? quantity,
    String? barcode,
    Function? onSuccess,
  }) async {
    // Infer the destination location from the line item if not provided
    if (destinationId > 0) {
      destination = destinationId;
    }

    destination ??= (orderDetail["destination"]) as int?;

    InvenTreePurchaseOrder? order = purchaseOrder;

    if (order != null) {
      showLoadingOverlay();
      final fields = await receiveFormFields(
        destination: destination,
        quantity: quantity,
        barcode: barcode,
      );
      hideLoadingOverlay();

      if (!context.mounted) {
        return;
      }

      await launchApiForm(
        context,
        L10().receiveItem,
        order.receive_url,
        fields,
        method: "POST",
        icon: TablerIcons.transition_right,
        onSuccess: (data) {
          if (onSuccess != null) {
            onSuccess();
          }
        },
      );
    }
  }
}

class InvenTreePOExtraLineItem extends InvenTreeExtraLineItem {
  InvenTreePOExtraLineItem() : super();

  InvenTreePOExtraLineItem.fromJson(Map<String, dynamic> json)
    : super.fromJson(json);

  @override
  InvenTreeModel createFromJson(Map<String, dynamic> json) =>
      InvenTreePOExtraLineItem.fromJson(json);

  @override
  String get URL => "order/po-extra-line/";

  @override
  List<String> get rolesRequired => ["purchase_order"];

  @override
  Future<Object?> goToDetailPage(BuildContext context) async {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ExtraLineDetailWidget(this)),
    );
  }
}
