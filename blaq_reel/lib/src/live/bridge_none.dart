import 'dart:async';

/// The editor's page, as the live preview sees it. Outside a browser there
/// is none: nothing arrives, and what is sent goes nowhere.
class StudioBridge {
  /// The bridge.
  StudioBridge();

  /// Messages from the editor, decoded from JSON.
  Stream<Map<String, Object?>> get messages => const Stream.empty();

  /// Posts [message] to the editor as JSON.
  void send(Map<String, Object?> message) {}

  /// The query of the preview's own address.
  Map<String, String> get query => const {};

  /// Reads every file through the studio, with [root] as the app's folder.
  void readFilesThroughStudio(String root) {}
}
