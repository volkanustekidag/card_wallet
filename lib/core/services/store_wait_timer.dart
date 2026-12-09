import 'dart:async';

import 'package:flutter/widgets.dart';

/// Gives up on a store that never answers a purchase: [limit] of the app
/// in the foreground with no result.
///
/// Time behind the store's sheet doesn't count. While it is up the app is
/// inactive (App Store) or paused (Play's billing screen), and people take
/// their time there: they read the price, confirm with Face ID, type a
/// password or add a card. Counting that turned slow buys and late cancels
/// into `purchase_failed` (reason `timeout`) with the sheet still open.
class StoreWaitTimer {
  StoreWaitTimer({required this.limit, required this.onTimeout}) {
    _listener = AppLifecycleListener(onStateChange: _onState);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) _arm();
  }

  final Duration limit;
  final VoidCallback onTimeout;
  late final AppLifecycleListener _listener;
  Timer? _timer;
  bool _done = false;

  void _arm() {
    _timer?.cancel();
    _timer = Timer(limit, () {
      if (_done) return;
      cancel();
      onTimeout();
    });
  }

  void _onState(AppLifecycleState state) {
    if (_done) return;
    if (state == AppLifecycleState.resumed) {
      // Back from the sheet with no answer yet: the full wait again.
      _arm();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  /// The store answered (or the attempt ended): stop for good.
  void cancel() {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    _listener.dispose();
  }
}
