import "package:flutter/material.dart";

import "package:inventree/api.dart";
import "package:inventree/l10.dart";

import "package:inventree/inventree/model.dart";
import "package:inventree/inventree/part.dart";
import "package:inventree/widget/link_icon.dart";

import "package:inventree/widget/paginator.dart";
import "package:inventree/widget/refreshable_state.dart";

class PartList extends StatefulWidget {
  const PartList(this.filters, {this.title = ""});

  final String title;

  final Map<String, String> filters;

  @override
  _PartListState createState() => _PartListState(filters, title);
}

class _PartListState extends RefreshableState<PartList> {
  _PartListState(this.filters, this.title);

  final String title;

  final Map<String, String> filters;

  @override
  String getAppBarTitle() => title.isNotEmpty ? title : L10().parts;

  @override
  Widget getBody(BuildContext context) {
    return PaginatedPartList(filters);
  }
}

class PaginatedPartList extends PaginatedSearchWidget {
  const PaginatedPartList(Map<String, String> filters)
    : super(filters: filters);

  @override
  String get searchTitle => L10().parts;

  @override
  _PaginatedPartListState createState() => _PaginatedPartListState();
}

class _PaginatedPartListState extends PaginatedSearchState<PaginatedPartList> {
  _PaginatedPartListState() : super();

  @override
  String get prefix => "part_";

  @override
  Map<String, String> get orderingOptions => {
    "name": L10().name,
    "in_stock": L10().stock,
    "IPN": L10().internalPartNumber,
    "total_in_stock": L10().totalStock,
    "creation_date": L10().creationDate,
  };

  @override
  Map<String, Map<String, dynamic>> get filterOptions => {
    "cascade": {
      "default": true,
      "label": L10().includeSubcategories,
      "help_text": L10().includeSubcategoriesDetail,
    },
    "active": {
      "label": L10().filterActive,
      "help_text": L10().filterActiveDetail,
      "tristate": true,
      "default": true,
    },
    "assembly": {
      "label": L10().filterAssembly,
      "help_text": L10().filterAssemblyDetail,
    },
    "component": {
      "label": L10().filterComponent,
      "help_text": L10().filterComponentDetail,
    },
    "is_template": {
      "label": L10().filterTemplate,
      "help_text": L10().filterTemplateDetail,
    },
    "locked": {
      "label": L10().filterLocked,
      "help_text": L10().filterLockedDetail,
    },
    "purchaseable": {
      "label": L10().filterPurchaseable,
      "help_text": L10().filterPurchaseableDetail,
    },
    "salable": {
      "label": L10().filterSalable,
      "help_text": L10().filterSalableDetail,
    },
    // Do not override the filter if this list only displays starred parts
    if (!widget.filters.containsKey("starred"))
      "starred": {
        "label": L10().filterStarred,
        "help_text": L10().filterStarredDetail,
      },
    "testable": {
      "label": L10().filterTestable,
      "help_text": L10().filterTestableDetail,
    },
    "trackable": {
      "label": L10().filterTrackable,
      "help_text": L10().filterTrackableDetail,
    },
    "virtual": {
      "label": L10().filterVirtual,
      "help_text": L10().filterVirtualDetail,
    },
    "has_stock": {
      "label": L10().filterInStock,
      "help_text": L10().filterInStockDetail,
    },
    "low_stock": {
      "label": L10().filterLowStock,
      "help_text": L10().filterLowStockDetail,
    },
    if (InvenTreeAPI().supportsPartOnOrderFilter)
      "on_order": {
        "label": L10().filterOnOrder,
        "help_text": L10().filterOnOrderDetail,
      },
  };

  @override
  Future<InvenTreePageResponse?> requestPage(
    int limit,
    int offset,
    Map<String, String> params,
  ) async {
    final page = await InvenTreePart().listPaginated(
      limit,
      offset,
      filters: params,
    );
    return page;
  }

  @override
  Widget buildItem(BuildContext context, InvenTreeModel model) {
    InvenTreePart part = model as InvenTreePart;

    return ListTile(
      title: Text(part.fullname),
      subtitle: Text(part.description),
      trailing: LargeText(part.stockString()),
      leading: InvenTreeAPI().getThumbnail(part.thumbnail),
      onTap: () {
        part.goToDetailPage(context);
      },
    );
  }
}
