import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Default AP settings for the ROVEX robotic arm Wi-Fi controller.
abstract final class RovexWifiDefaults {
  static const String apSsid = 'ROVEX-ARM';
  static const String host = '192.168.4.1';
  static const int port = 81;
}

/// Abstract WebSocket connection handle for testability and decoupling.
abstract interface class RovexSocketConnection {
  Future<void> get ready;
  Stream<dynamic> get stream;
  void sendText(String payload);
  Future<void> close();
}

/// Factory creating a [RovexSocketConnection] for a given WebSocket [Uri].
typedef RovexSocketFactory = RovexSocketConnection Function(Uri uri);

/// Production implementation backed by [WebSocketChannel].
class WebSocketChannelConnection implements RovexSocketConnection {
  WebSocketChannelConnection(Uri uri)
      : _channel = WebSocketChannel.connect(uri);

  final WebSocketChannel _channel;

  @override
  Future<void> get ready => _channel.ready;

  @override
  Stream<dynamic> get stream => _channel.stream;

  @override
  void sendText(String payload) {
    _channel.sink.add(payload);
  }

  @override
  Future<void> close() async {
    await _channel.sink.close();
  }
}

/// Default production socket factory using [WebSocketChannel.connect].
RovexSocketConnection defaultRovexSocketFactory(Uri uri) {
  return WebSocketChannelConnection(uri);
}
