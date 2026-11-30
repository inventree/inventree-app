/*
 * Unit tests for APIFormField (no server or widgets required)
 */

import "package:flutter_test/flutter_test.dart";
import "package:inventree/api.dart";
import "package:inventree/api_form.dart";
import "package:inventree/inventree/sentry.dart";

void main() {
  group("Form Response Data:", () {
    test("Object", () async {
      expect(
        formResponseData(APIResponse(statusCode: 201, data: {"pk": 1})),
        equals({"pk": 1}),
      );
    });

    // Stock item creation returns a list (API v383+)
    test("Single Item List", () async {
      expect(
        formResponseData(
          APIResponse(
            statusCode: 201,
            data: [
              {"pk": 7, "quantity": 5},
            ],
          ),
        ),
        equals({"pk": 7, "quantity": 5}),
      );
    });

    test("Multiple Item List", () async {
      final result = formResponseData(
        APIResponse(
          statusCode: 201,
          data: [
            {"pk": 7},
            {"pk": 8},
          ],
        ),
      );

      expect(result.containsKey("pk"), isFalse);
      expect(result["results"], hasLength(2));
    });

    test("Empty", () async {
      expect(formResponseData(APIResponse(statusCode: 201)), isEmpty);
      expect(
        formResponseData(APIResponse(statusCode: 201, data: [])),
        equals({"results": []}),
      );
    });
  });

  group("Extract Fields:", () {
    test("Invalid Response", () async {
      expect(extractFields(APIResponse()), isEmpty);
      expect(extractFields(APIResponse(statusCode: 500)), isEmpty);
    });

    test("No Actions", () async {
      expect(
        extractFields(APIResponse(statusCode: 200, data: {"name": "x"})),
        isEmpty,
      );

      expect(
        extractFields(
          APIResponse(statusCode: 200, data: {"actions": <String, dynamic>{}}),
        ),
        isEmpty,
      );
    });

    test("Action Priority", () async {
      Map<String, dynamic> fields(Map<String, dynamic> actions) =>
          extractFields(
            APIResponse(statusCode: 200, data: {"actions": actions}),
          );

      expect(
        fields({
          "POST": {"a": {}},
          "PUT": {"b": {}},
        }).keys,
        equals(["a"]),
      );

      expect(
        fields({
          "PUT": {"b": {}},
          "PATCH": {"c": {}},
        }).keys,
        equals(["b"]),
      );

      expect(
        fields({
          "PATCH": {"c": {}},
        }).keys,
        equals(["c"]),
      );
    });
  });

  group("Form Field:", () {
    test("Defaults", () async {
      final field = APIFormField("name", {});

      expect(field.pk_field, equals("pk"));
      expect(field.api_url, equals(""));
      expect(field.model, equals(""));
      expect(field.hidden, isFalse);
      expect(field.nested, isFalse);
      expect(field.parent, equals(""));
      expect(field.isSimple, isTrue);
      expect(field.readOnly, isFalse);
      expect(field.multiline, isFalse);
      expect(field.required, isFalse);
      expect(field.type, equals(""));
      expect(field.label, equals(""));
      expect(field.helpText, equals(""));
      expect(field.placeholderText, equals(""));
      expect(field.choices, isEmpty);
      expect(field.value, isNull);
      expect(field.defaultValue, isNull);
      expect(field.filters, isEmpty);
      expect(field.hasErrors(), isFalse);
      expect(field.renderValueToString(), equals(""));
    });

    test("Parameters", () async {
      final field = APIFormField("part", {"label": "Local Label"});

      field.definition = {
        "label": "Server Label",
        "help_text": "Select a part",
        "type": "related field",
        "required": true,
        "read_only": false,
        "model": "part",
        "api_url": "/api/part/",
        "placeholder": "Part",
        "choices": [
          {"value": 1, "display_name": "One"},
        ],
      };

      // Local data takes priority over the server definition
      expect(field.label, equals("Local Label"));

      expect(field.helpText, equals("Select a part"));
      expect(field.type, equals("related field"));
      expect(field.required, isTrue);
      expect(field.readOnly, isFalse);
      expect(field.model, equals("part"));
      expect(field.api_url, equals("/api/part/"));
      expect(field.placeholderText, equals("Part"));
      expect(field.choices.length, equals(1));
      expect(field.getParameter("missing"), isNull);
    });

    test("Value", () async {
      final field = APIFormField("quantity", {});

      field.definition = {"default": 1};
      expect(field.value, equals(1));

      field.data["instance_value"] = 5;
      expect(field.value, equals(5));

      // Value is not rendered from the default or instance value
      expect(field.renderValueToString(), equals(""));

      field.setFieldValue(10);
      expect(field.value, equals(10));
      expect(field.renderValueToString(), equals("10"));
    });

    test("Lookup Path", () async {
      expect(APIFormField("name", {}).lookupPath, equals("name"));

      expect(
        APIFormField("quantity", {"parent": "items"}).lookupPath,
        equals("items.child"),
      );

      expect(
        APIFormField("quantity", {"nested": true}).lookupPath,
        equals("children.quantity"),
      );

      final field = APIFormField("quantity", {
        "parent": "items",
        "nested": true,
      });

      expect(field.isSimple, isFalse);
      expect(field.lookupPath, equals("items.child.children.quantity"));
    });

    test("Filters", () async {
      final field = APIFormField("location", {
        "filters": {"structural": false, "parent": 3},
      });

      field.definition = {
        "filters": {"active": true, "parent": 1},
        "instance_filters": {"category": 2},
      };

      // Filters are merged, with local filters taking priority
      expect(
        field.filters,
        equals({
          "active": "true",
          "parent": "3",
          "category": "2",
          "structural": "false",
        }),
      );

      // Malformed filters are ignored
      final invalid = APIFormField("location", {"filters": "invalid"});
      invalid.definition = {"filters": 1, "instance_filters": []};

      expect(invalid.filters, isEmpty);
    });
  });

  // Regression tests for:
  // TypeError: type 'String' is not a subtype of type 'int' of 'index'
  // (a non-Map related item crashed the form on submit)
  group("Related Field Items:", () {
    APIFormField relatedField({String? pkField}) {
      final field = APIFormField("plugin", {
        if (pkField != null) "pk_field": pkField,
      });

      field.definition = {
        "type": "related field",
        "model": "pluginconfig",
        "api_url": "/api/plugins/",
      };

      return field;
    }

    test("Item PK", () async {
      final field = relatedField();

      expect(field.relatedItemPk(null), isNull);
      expect(field.relatedItemPk({"pk": 3, "name": "x"}), equals(3));

      // Custom primary key field
      expect(
        relatedField(pkField: "key").relatedItemPk({"pk": 1, "key": "zebra"}),
        equals("zebra"),
      );
    });

    test("Invalid Item PK", () async {
      final field = relatedField(pkField: "key");

      // These previously threw a TypeError
      expect(field.relatedItemPk([1, 2, 3]), isNull);
      expect(field.relatedItemPk(["a", "b"]), isNull);
      expect(field.relatedItemPk("zebra"), isNull);
      expect(field.relatedItemPk(7), isNull);
    });

    test("Initial Data", () async {
      final field = relatedField();

      expect(field.setInitialData({"pk": 1}), isTrue);
      expect(field.initial_data, equals({"pk": 1}));

      // Invalid data is rejected, and clears any previous data
      for (final data in [
        [
          {"pk": 1},
        ],
        "text",
        1,
        null,
      ]) {
        field.setInitialData({"pk": 1});
        expect(field.setInitialData(data, url: "/api/plugins/x/"), isFalse);
        expect(field.initial_data, isNull);
      }
    });

    test("Search Results", () async {
      final field = relatedField();

      // Paginated results
      expect(
        field.relatedFieldResults(
          APIResponse(
            statusCode: 200,
            data: {
              "count": 2,
              "results": [
                {"pk": 1},
                {"pk": 2},
              ],
            },
          ),
        ),
        equals([
          {"pk": 1},
          {"pk": 2},
        ]),
      );

      // Non-object items are discarded
      expect(
        field.relatedFieldResults(
          APIResponse(
            statusCode: 200,
            data: [
              {"pk": 1},
              "text",
              [1, 2],
              3,
            ],
          ),
        ),
        equals([
          {"pk": 1},
        ]),
      );

      expect(
        field.relatedFieldResults(APIResponse(statusCode: 200, data: "text")),
        isEmpty,
      );
    });

    test("Sentry Context", () async {
      final field = relatedField(pkField: "key");

      final context = field.sentryContext(
        item: ["a", "b"],
        url: "https://my.server.com/inventree/api/plugins/x/?mixin=labels",
      );

      expect(context["field"], equals("plugin"));
      expect(context["type"], equals("related field"));
      expect(context["model"], equals("pluginconfig"));
      expect(context["api_url"], equals("/api/plugins/"));
      expect(context["pk_field"], equals("key"));
      expect(context["itemType"], equals("List<String>"));
      expect(context["itemLength"], equals("2"));

      // Server address and query string are removed
      expect(context["url"], equals("/api/plugins/x/"));

      // Item contents are not included
      expect(context.values.any((v) => v.contains("a, b")), isFalse);
    });
  });

  group("Sentry URL Path:", () {
    test("Strip Server and Query", () async {
      expect(sentryUrlPath(""), equals(""));
      expect(sentryUrlPath("/api/part/1/"), equals("/api/part/1/"));
      expect(sentryUrlPath("/api/part/?search=abc"), equals("/api/part/"));
      expect(
        sentryUrlPath("https://my.server.com:8000/api/part/1/?a=b#frag"),
        equals("/api/part/1/"),
      );
      expect(
        sentryUrlPath("https://my.server.com/inventree/api/part/1/"),
        equals("/api/part/1/"),
      );
      expect(sentryUrlPath("part/1/?a=b"), equals("part/1/"));
    });
  });

  group("Form Field Errors:", () {
    test("Simple Field", () async {
      final field = APIFormField("name", {});

      field.extractErrorMessages(
        APIResponse(
          statusCode: 400,
          data: {
            "name": ["This field is required", "Too short"],
          },
        ),
      );

      expect(field.hasErrors(), isTrue);
      expect(
        field.errorMessages(),
        equals(["This field is required", "Too short"]),
      );

      // Single string error message
      field.extractErrorMessages(
        APIResponse(statusCode: 400, data: {"name": "Invalid name"}),
      );

      expect(field.errorMessages(), equals(["Invalid name"]));

      // No error for this field
      field.extractErrorMessages(
        APIResponse(statusCode: 400, data: {"other": "error"}),
      );

      expect(field.hasErrors(), isFalse);
    });

    test("Nested Field", () async {
      final field = APIFormField("quantity", {
        "parent": "items",
        "nested": true,
      });

      // Errors returned as a list (one entry per nested item)
      field.extractErrorMessages(
        APIResponse(
          statusCode: 400,
          data: {
            "items": [
              {
                "quantity": ["Must be positive"],
              },
            ],
          },
        ),
      );

      expect(field.errorMessages(), equals(["Must be positive"]));

      // Errors returned as a map
      field.extractErrorMessages(
        APIResponse(
          statusCode: 400,
          data: {
            "items": {"quantity": "Invalid quantity"},
          },
        ),
      );

      expect(field.errorMessages(), equals(["Invalid quantity"]));

      // Parent element is missing
      field.extractErrorMessages(APIResponse(statusCode: 400, data: {}));

      expect(field.hasErrors(), isFalse);
    });

    test("Nested Field Without Parent", () async {
      // A nested field with no parent cannot be matched to errors
      final field = APIFormField("quantity", {"nested": true});

      field.extractErrorMessages(
        APIResponse(statusCode: 400, data: {"quantity": "error"}),
      );

      expect(field.hasErrors(), isFalse);
    });
  });
}
