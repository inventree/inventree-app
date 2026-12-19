import "package:flutter/material.dart";
import "package:flutter_tabler_icons/flutter_tabler_icons.dart";
import "package:flutter_test/flutter_test.dart";

import "package:inventree/settings/login.dart";
import "package:inventree/settings/release.dart";
import "package:inventree/settings/select_server.dart";
import "package:inventree/widget/home.dart";

import "../support/screen.dart";

// The home screen, the server list, login and logout
class ServerRobot {
  ServerRobot(this.screen);

  final Screen screen;

  static const String demoServer = "InvenTree Demo";

  Finder get _home => find.byType(InvenTreeHomePage);
  Finder get _login => find.byType(InvenTreeLoginWidget);

  Finder _tile(String title) => screen.row(InvenTreeHomePage, title);

  // A fresh install opens the release notes on top of the home screen
  Future<void> closeReleaseNotes() async {
    await screen.tap(
      find.descendant(
        of: find.byType(ReleaseNotesWidget),
        matching: find.byType(BackButton),
      ),
      "the back button of the release notes",
    );
  }

  Future<void> goHome() async {
    // Not more pages than a journey can have open
    for (int i = 0; i < 10 && _home.evaluate().isEmpty; i++) {
      await screen.tap(
        find.ancestor(
          of: find.byType(BackButtonIcon),
          matching: find.byType(IconButton),
        ),
        "a back button",
      );
    }
  }

  // From the home screen
  Future<void> openServerList() async {
    await screen.tap(
      find.descendant(
        of: find.descendant(of: _home, matching: find.byType(AppBar)),
        matching: find.byIcon(TablerIcons.server),
      ),
      "the server button of the home screen",
    );
  }

  Future<void> selectDemoServer() async {
    await screen.tap(
      screen.row(InvenTreeSelectServerWidget, demoServer),
      "'${demoServer}' in the server list",
    );
  }

  Future<void> login(String username, String password) async {
    await screen.waitForOne(_login, "the login page");
    await screen.enter("Username", username);
    await screen.enter("Password", password);

    // The title of the page is "Login" too
    final button = find.descendant(
      of: _login,
      matching: find.widgetWithText(ElevatedButton, "Login"),
    );
    await screen.tester.ensureVisible(button);
    await screen.tap(button, "the Login button");
  }

  // From the server list
  Future<void> logout() async {
    await screen.tap(find.byTooltip("Actions"), "the Actions button");
    await screen.tap(find.text("Logout Profile"), "'Logout Profile'");
  }

  // The app shows these only after it has loaded what the user may do
  Future<void> expectConnectedHome() async {
    await screen.waitFor(
      "the home screen of '${demoServer}' with Parts and Stock",
      () =>
          _home.evaluate().length == 1 &&
          screen.textsIn(_home).contains(demoServer) &&
          _tile("Parts").evaluate().length == 1 &&
          _tile("Stock").evaluate().length == 1,
    );
  }

  void expectNotConnected() {
    expect(
      _tile("Parts").evaluate().length + _tile("Stock").evaluate().length,
      0,
      reason: "Expected no Parts or Stock before the login",
    );
  }

  Future<void> expectPasswordRequired() async {
    await screen.waitForOne(_login, "the login page after the logout");

    final String password = screen.fieldValue("Password");
    expect(
      password.length,
      0,
      reason: "Expected an empty password field after the logout",
    );
  }
}
