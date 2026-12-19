# End-to-end tests

These tests run the whole app on a device, against a real server.

## Run

Start one Android emulator, then:

```
fvm flutter test integration_test
```

This installs the debug app on the device, and removes it with its data afterwards.

By default the tests use the public demo server (https://demo.inventree.org) and its published `allaccess` account.
For another server with the demo dataset:

```
fvm flutter test integration_test --dart-define=E2E_SERVER=<url> --dart-define=E2E_USERNAME=<user> --dart-define=E2E_PASSWORD=<password>
```

The tests select "InvenTree Demo" in the app, so another server also needs a way to add its profile first. This is not done yet.

## Layout

- `*_test.dart`: one file per journey. The numbers in the comments are its steps.
- `robots/`: taps and checks, one file per area of the app.
- `support/screen.dart`: waiting, tapping and reading the screen.
- `support/test_server.dart`: direct access to the server, to check what was saved and to clean up.
