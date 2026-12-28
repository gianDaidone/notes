import 'dart:async';

import 'package:flutter/services.dart';

import '../core/constants.dart';

const _channel = MethodChannel('securevault/clipboard');
Timer? _clearTimer;

/// Copia una password negli appunti e la rimuove dopo [clipboardClearAfter].
/// Su Android il testo è marcato come riservato (vedi SensitiveClipboard.kt).
Future<void> copySecret(String text) async {
  try {
    await _channel.invokeMethod<void>('copy', {
      'text': text,
      'clearAfterMs': clipboardClearAfter.inMilliseconds,
    });
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: text));
    _clearTimer?.cancel();
    _clearTimer = Timer(
      clipboardClearAfter,
      () => Clipboard.setData(const ClipboardData(text: '')),
    );
  }
}
