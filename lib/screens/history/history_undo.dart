import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../state/history_controller.dart';

/// The "Deleted · Undo" snackbar shared by the history list and the detail page.
///
/// [HistoryController] keeps a single undo step. Each snackbar holds a token;
/// only the snackbar whose deletion is still the latest may undo it, and it
/// drops the pending undo when it closes without being used. A quicker second
/// delete therefore never lets the first snackbar restore (or forget) the
/// wrong result.
abstract final class HistoryUndoSnackBar {
  static Object? _activeToken;

  static const Duration duration = Duration(seconds: 5);

  /// Shows [message] with an Undo action on [messenger], replacing any
  /// snackbar currently shown. With [persist] (use it when
  /// `MediaQuery.accessibleNavigationOf` is true) the snackbar stays until the
  /// user acts or closes it.
  static void show(
    ScaffoldMessengerState messenger, {
    required HistoryController history,
    required L10n l10n,
    required String message,
    bool persist = false,
  }) {
    final Object token = Object();
    _activeToken = token;
    messenger.removeCurrentSnackBar();
    final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> controller = messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        persist: persist,
        showCloseIcon: persist,
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () {
            if (!identical(_activeToken, token)) return;
            _activeToken = null;
            unawaited(history.undo());
          },
        ),
      ),
    );
    unawaited(
      controller.closed.then((SnackBarClosedReason reason) {
        if (reason == SnackBarClosedReason.action || !identical(_activeToken, token)) return;
        _activeToken = null;
        history.dropUndo();
      }),
    );
  }
}
