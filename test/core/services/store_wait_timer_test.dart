import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_app/core/services/store_wait_timer.dart';

void main() {
  const limit = Duration(seconds: 30);

  void go(WidgetTester tester, AppLifecycleState state) =>
      tester.binding.handleAppLifecycleStateChanged(state);

  testWidgets('no answer with the app in front: gives up after the limit',
      (tester) async {
    go(tester, AppLifecycleState.resumed);
    var fired = 0;
    final t = StoreWaitTimer(limit: limit, onTimeout: () => fired++);
    await tester.pump(const Duration(seconds: 29));
    expect(fired, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(fired, 1);
    t.cancel();
  });

  testWidgets('a long time on the store sheet is not a timeout',
      (tester) async {
    go(tester, AppLifecycleState.resumed);
    var fired = 0;
    final t = StoreWaitTimer(limit: limit, onTimeout: () => fired++);
    await tester.pump(const Duration(seconds: 5));
    // The App Store sheet (inactive) or Play's billing screen (paused).
    go(tester, AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 3));
    go(tester, AppLifecycleState.hidden);
    go(tester, AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 3));
    expect(fired, 0);
    // Back with no answer yet: the full wait again.
    go(tester, AppLifecycleState.hidden);
    go(tester, AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 1));
    go(tester, AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 29));
    expect(fired, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(fired, 1);
    t.cancel();
  });

  testWidgets('cancelled when the store answers: never fires', (tester) async {
    go(tester, AppLifecycleState.resumed);
    var fired = 0;
    final t = StoreWaitTimer(limit: limit, onTimeout: () => fired++);
    t.cancel();
    go(tester, AppLifecycleState.inactive);
    go(tester, AppLifecycleState.resumed);
    await tester.pump(const Duration(minutes: 2));
    expect(fired, 0);
  });
}
