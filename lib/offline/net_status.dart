import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Whether the phone has a network connection right now, and what kind.
/// It does not prove the teacher server can be reached; calls to the server
/// still fall back to offline answers if they fail.
class NetStatus extends ChangeNotifier {
  NetStatus({Connectivity? connectivity}) : _c = connectivity;

  final Connectivity? _c;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool online = true;
  bool onMobileData = false;

  /// For tests: start in a given state without the plugin.
  NetStatus.fixed({this.online = true}) : _c = null;

  Future<void> init() async {
    final c = _c ?? Connectivity();
    try {
      _apply(await c.checkConnectivity());
      _sub = c.onConnectivityChanged.listen(_apply, onError: (_) {});
    } catch (_) {
      // No plugin (tests, some browsers): assume online.
    }
  }

  void _apply(List<ConnectivityResult> r) {
    final on = r.any((x) => x != ConnectivityResult.none);
    final mobile = r.contains(ConnectivityResult.mobile) && !r.contains(ConnectivityResult.wifi);
    if (on != online || mobile != onMobileData) {
      online = on;
      onMobileData = mobile;
      notifyListeners();
    }
  }

  /// Lets tests and the debug menu flip the state.
  void set(bool value) {
    if (value == online) return;
    online = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
