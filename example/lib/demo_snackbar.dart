import 'package:material_ui/material_ui.dart';

/// Shared SnackBar helper for the example surfaces: hide any current
/// banner, then show [message]. Example code only.
extension DemoSnackBarX on BuildContext {
  /// Shows [message] as a SnackBar, replacing any current one.
  void showDemoSnackBar(String message) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
