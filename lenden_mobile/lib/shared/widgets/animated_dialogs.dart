import 'package:flutter/material.dart';
import 'package:awesome_dialog/awesome_dialog.dart';

/// Animated dialogs for success, error, warning, and info messages
class AnimatedDialogs {
  /// Show success dialog with animation
  static Future<void> showSuccess({
    required BuildContext context,
    required String title,
    required String message,
    VoidCallback? onDismiss,
  }) async {
    await AwesomeDialog(
      context: context,
      dialogType: DialogType.success,
      animType: AnimType.scale,
      title: title,
      desc: message,
      btnOkText: 'Great!',
      btnOkOnPress: () {
        onDismiss?.call();
      },
      dismissOnTouchOutside: false,
    ).show();
  }

  /// Show error dialog with animation
  static Future<void> showError({
    required BuildContext context,
    required String title,
    required String message,
    VoidCallback? onDismiss,
  }) async {
    await AwesomeDialog(
      context: context,
      dialogType: DialogType.error,
      animType: AnimType.scale,
      title: title,
      desc: message,
      btnOkText: 'OK',
      btnOkOnPress: () {
        onDismiss?.call();
      },
      btnOkColor: Colors.red,
    ).show();
  }

  /// Show warning dialog with animation
  static Future<void> showWarning({
    required BuildContext context,
    required String title,
    required String message,
    String? btnCancelText,
    String? btnOkText,
    VoidCallback? onCancel,
    VoidCallback? onConfirm,
  }) async {
    await AwesomeDialog(
      context: context,
      dialogType: DialogType.warning,
      animType: AnimType.scale,
      title: title,
      desc: message,
      btnCancelText: btnCancelText ?? 'Cancel',
      btnCancelOnPress: () {
        onCancel?.call();
      },
      btnOkText: btnOkText ?? 'OK',
      btnOkOnPress: () {
        onConfirm?.call();
      },
      btnOkColor: Colors.orange,
    ).show();
  }

  /// Show info dialog with animation
  static Future<void> showInfo({
    required BuildContext context,
    required String title,
    required String message,
    VoidCallback? onDismiss,
  }) async {
    await AwesomeDialog(
      context: context,
      dialogType: DialogType.info,
      animType: AnimType.scale,
      title: title,
      desc: message,
      btnOkText: 'Got it',
      btnOkOnPress: () {
        onDismiss?.call();
      },
      btnOkColor: Colors.blue,
    ).show();
  }

  /// Show loading dialog
  static void showLoading(BuildContext context, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => WillPopScope(
        onWillPop: () async => false,
        child: Dialog(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(width: 20),
                Text(message),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Hide loading dialog
  static void hideLoading(BuildContext context) {
    Navigator.of(context, rootNavigator: true).pop();
  }
}
