import "dart:async";
import "dart:convert";
import "dart:io";

import "package:http/http.dart" as http;

const String demoServerUrl = "https://demo.inventree.org";

// Override with --dart-define, e.g. to use a local server. Without a trailing slash
const String e2eServer = String.fromEnvironment(
  "E2E_SERVER",
  defaultValue: demoServerUrl,
);

// Published demo account: full access, but not a superuser
const String e2eUsername = String.fromEnvironment(
  "E2E_USERNAME",
  defaultValue: "allaccess",
);

const String e2ePassword = String.fromEnvironment(
  "E2E_PASSWORD",
  defaultValue: "nolimits",
);

/*
 * Direct access to the server, to check what the app saved and to clean up.
 * Does not use any code from the app.
 *
 * Every request sends the credentials, so there is no token which can expire.
 * Timeouts, network errors, 429 and 5xx responses are retried until [patience] runs out.
 */
class TestServer {
  TestServer({this.patience = const Duration(seconds: 30)});

  final Duration patience;

  final http.Client _client = http.Client();

  /*
   * All records at [path] (e.g. "stock/") where [field] equals [value].
   *
   * The server ignores unknown filters and returns every record,
   * so throw an error if any returned record does not match.
   */
  Future<List<Map<String, dynamic>>> find(
    String path,
    String field,
    String value,
  ) async {
    final response = await _send("GET", path, {field: value, "limit": "100"});
    _expectStatus(response, [200], "GET ${path}?${field}=${value}");

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = (data["results"] as List).cast<Map<String, dynamic>>();

    for (final record in records) {
      if (record[field].toString() != value) {
        throw StateError(
          "Filter '${field}=${value}' on ${path} returned a record with "
          "${field}='${record[field]}' (${data["count"]} records in total). "
          "The server may ignore this filter: do not use it",
        );
      }
    }

    if (data["count"] != records.length) {
      throw StateError(
        "${data["count"]} records on ${path} have ${field}=${value}, "
        "which is more than one page. Use a more specific value",
      );
    }

    return records;
  }

  /*
   * Records at [path] where the server finds [text] in any field, at most 100.
   * Compare the field you mean: other fields and parts of a text match too.
   */
  Future<List<Map<String, dynamic>>> search(String path, String text) async {
    final response = await _send("GET", path, {"search": text, "limit": "100"});
    _expectStatus(response, [200], "GET ${path}?search=${text}");

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data["results"] as List).cast<Map<String, dynamic>>();
  }

  // What the server suggests for [field] of a new record, e.g. the next free reference
  Future<String> suggestedValue(String path, String field) async {
    final response = await _send("OPTIONS", path);
    _expectStatus(response, [200], "OPTIONS ${path}");

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final fields = (data["actions"] as Map)["POST"] as Map;
    return (fields[field] as Map)["default"] as String;
  }

  // The record with this ID, or null if it does not exist
  Future<Map<String, dynamic>?> get(String path, int id) async {
    final response = await _send("GET", "${path}${id}/");
    _expectStatus(response, [200, 404], "GET ${path}${id}/");

    if (response.statusCode == 404) return null;

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<bool> exists(String path, int id) async => await get(path, id) != null;

  // The history (audit log) of one record, newest first
  Future<List<Map<String, dynamic>>> history(String modelType, int id) async {
    final response = await _send("GET", "audit/", {
      "model_type": modelType,
      "model_id": "${id}",
      "limit": "100",
    });
    _expectStatus(response, [200], "GET audit/ for ${modelType} ${id}");

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final entries = (data["results"] as List).cast<Map<String, dynamic>>();

    // The server ignores unknown filters, see find()
    if (entries.any(
      (entry) =>
          entry["model_type"] != modelType ||
          "${entry["object_pk"]}" != "${id}",
    )) {
      throw StateError("The server returned the history of other records");
    }

    return entries;
  }

  Future<Map<String, dynamic>> create(
    String path,
    Map<String, dynamic> body,
  ) async {
    // Not retried: a request which timed out may have created the record
    final response = await _request("POST", path, {}, body);
    _expectStatus(response, [201], "POST ${path}");

    final data = jsonDecode(response.body);

    // Creating stock returns a list of items
    return (data is List ? data.single : data) as Map<String, dynamic>;
  }

  // Delete a record. It may be gone already, e.g. if a retried request got through
  Future<void> delete(String path, int id) async {
    final response = await _send("DELETE", "${path}${id}/");
    _expectStatus(response, [204, 404], "DELETE ${path}${id}/");
  }

  // Only proves something if the record was seen before
  Future<void> waitUntilGone(String path, int id) async {
    final deadline = DateTime.now().add(patience);

    while (await exists(path, id)) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException("${path}${id}/ still exists", patience);
      }

      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  void close() => _client.close();

  Future<http.Response> _send(
    String method,
    String path, [
    Map<String, String> query = const {},
  ]) async {
    final deadline = DateTime.now().add(patience);

    while (true) {
      String problem;

      try {
        final response = await _request(method, path, query);

        if (response.statusCode < 500 && response.statusCode != 429) {
          return response;
        }

        problem = "status ${response.statusCode}";
      } on TimeoutException {
        problem = "timeout";
      } on IOException catch (error) {
        problem = "${error}";
      } on http.ClientException catch (error) {
        problem = "${error}";
      }

      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException("${method} ${path}: ${problem}", patience);
      }

      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  Future<http.Response> _request(
    String method,
    String path,
    Map<String, String> query, [
    Map<String, dynamic>? body,
  ]) async {
    final uri = Uri.parse("${e2eServer}/api/${path}");
    final request = http.Request(
      method,
      query.isEmpty ? uri : uri.replace(queryParameters: query),
    );

    final credentials = base64Encode(
      utf8.encode("${e2eUsername}:${e2ePassword}"),
    );

    request.headers["Accept"] = "application/json";
    request.headers["Authorization"] = "Basic ${credentials}";

    if (body != null) {
      request.headers["Content-Type"] = "application/json";
      request.body = jsonEncode(body);
    }

    return _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 10));
  }

  void _expectStatus(http.Response response, List<int> expected, String what) {
    if (expected.contains(response.statusCode)) return;

    throw HttpException("${what}: ${response.statusCode} ${response.body}");
  }
}
