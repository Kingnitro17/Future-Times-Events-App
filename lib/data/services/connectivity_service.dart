import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum ConnectivityState { unknown, offline, online }

class ConnectivityService extends ChangeNotifier {
  ConnectivityService(
      {required this.healthUri,
      http.Client? client,
      this.pollInterval = const Duration(seconds: 30)})
      : _client = client ?? http.Client();
  final Uri healthUri;
  final http.Client _client;
  final Duration pollInterval;
  Timer? _timer;
  ConnectivityState _state = ConnectivityState.unknown;
  bool _checking = false;
  ConnectivityState get state => _state;
  bool get isOnline => _state == ConnectivityState.online;
  bool get isOffline => _state == ConnectivityState.offline;

  Future<bool> refresh() async {
    if (_checking) return isOnline;
    _checking = true;
    try {
      final response =
          await _client.get(healthUri).timeout(const Duration(seconds: 8));
      _setState(response.statusCode >= 200 && response.statusCode < 500
          ? ConnectivityState.online
          : ConnectivityState.offline);
    } catch (_) {
      _setState(ConnectivityState.offline);
    } finally {
      _checking = false;
    }
    return isOnline;
  }

  void start() {
    if (_timer != null) return;
    unawaited(refresh());
    _timer = Timer.periodic(pollInterval, (_) => refresh());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _setState(ConnectivityState next) {
    if (_state == next) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    _client.close();
    super.dispose();
  }
}
