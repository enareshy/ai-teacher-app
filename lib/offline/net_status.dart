import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
      await _apply(await c.checkConnectivity());
      _sub = c.onConnectivityChanged.listen(_apply, onError: (_) {});
    } catch (_) {
      // No plugin (tests, some browsers): assume online.
    }
  }

  /// Addresses tried when the plugin says there is no network. On Windows
  /// (and behind some proxies) the system can report no network while the
  /// internet works, so a real request decides.
  static const _probes = ['https://www.gstatic.com/generate_204', 'https://ncert.nic.in/'];

  /// Overridable in tests.
  @visibleForTesting
  static Future<bool> Function() probe = _probe;

  static Future<bool> _probe() async {
    for (final u in _probes) {
      try {
        final res = await http.head(Uri.parse(u)).timeout(const Duration(seconds: 6));
        if (res.statusCode < 500) return true;
      } catch (_) {}
    }
    return false;
  }

  Future<void> _apply(List<ConnectivityResult> r) async {
    var on = r.any((x) => x != ConnectivityResult.none);
    if (!on) {
      try {
        on = await probe();
      } catch (_) {}
      if (on) debugPrint('NetStatus: system reports no network, but the internet answered; staying online.');
    }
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
