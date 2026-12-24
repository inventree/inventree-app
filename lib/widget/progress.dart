import "dart:io";

import "package:flutter/material.dart";
import "package:inventree/app_colors.dart";
import "package:inventree/helpers.dart";
import "package:inventree/widget/link_icon.dart";
import "package:one_context/one_context.dart";

/*
 * A simplified linear progress bar widget,
 * with standardized color depiction
 */
Widget ProgressBar(double value, {double maximum = 1.0}) {
  double v = 0;

  if (value <= 0 || maximum <= 0) {
    v = 0;
  } else {
    v = value / maximum;
  }

  return LinearProgressIndicator(
    value: v,
    backgroundColor: COLOR_GRAY_LIGHT,
    color: v >= 1 ? COLOR_SUCCESS : COLOR_WARNING,
  );
}

Widget ProgressText(double value, {double maximum = 1.0}) {
  Color textColor = value < maximum ? COLOR_WARNING : COLOR_SUCCESS;

  String v = simpleNumberString(value);
  String m = simpleNumberString(maximum);

  return LargeText("${v} / ${m}", color: textColor);
}

/*
 * Construct a circular progress indicator
 */
Widget progressIndicator() {
  return Center(child: CircularProgressIndicator());
}

/*
 * A loading indicator which covers the entire screen.
 *
 * The overlay cannot be modified while widgets are being built,
 * so the indicator is inserted at the end of the frame.
 * It may be hidden (and even shown again) before that happens.
 */
class LoadingOverlay {
  LoadingOverlay._();

  static OverlayEntry? _entry;

  // True once _entry has been inserted into the overlay
  static bool _inserted = false;

  static void show(BuildContext context) {
    if (_entry != null) {
      return;
    }

    final OverlayState overlay = Overlay.of(context);
    final ThemeData theme = Theme.of(
      context,
    ).copyWith(colorScheme: ColorScheme.fromSwatch());

    final OverlayEntry entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Container(color: const Color(0x99ffffff)),
          Theme(data: theme, child: progressIndicator()),
        ],
      ),
    );

    _entry = entry;
    _inserted = false;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Ignore if this entry was hidden before it could be inserted
      if (identical(_entry, entry) && overlay.mounted) {
        overlay.insert(entry);
        _inserted = true;
      }
    });
  }

  static void hide() {
    final OverlayEntry? entry = _entry;

    if (entry == null) {
      return;
    }

    if (_inserted) {
      entry.remove();
    }

    entry.dispose();

    _entry = null;
    _inserted = false;
  }
}

void showLoadingOverlay() {
  // Do not show overlay if running unit tests
  if (Platform.environment.containsKey("FLUTTER_TEST")) {
    return;
  }

  BuildContext? context = OneContext.hasContext ? OneContext().context : null;

  if (context == null) {
    return;
  }

  LoadingOverlay.show(context);
}

void hideLoadingOverlay() {
  LoadingOverlay.hide();
}
