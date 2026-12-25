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

The tests then add that server in the app first. Write the URL without a trailing slash.

For a server on your own machine, make its port available on the device and use `http://localhost:8000`:

```
adb reverse tcp:8000 tcp:8000
```

## CI

`.github/workflows/integration.yaml` runs the tests on an Android emulator, against an InvenTree server with the demo dataset
which it starts itself. If they fail, the server log and the device log are attached to the run.

## Layout

- `*_test.dart`: one file per journey. The numbers in the comments are its steps.
- `robots/`: taps and checks, one file per area of the app.
- `support/screen.dart`: waiting, tapping and reading the screen.
- `support/test_server.dart`: direct access to the server, to check what was saved and to clean up.
- `support/test_purchase_order.dart`: a placed purchase order made for one test, and its cleanup.
