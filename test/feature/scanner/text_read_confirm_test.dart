import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_app/feature/scanner/live_scanner_page.dart';
import 'package:wallet_app/feature/scanner/scan_analyzer.dart';

void main() {
  final t0 = DateTime(2026, 12, 9, 12);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
  const card = CardHit('4111111111111111');
  const other = CardHit('5500005555555559');

  test('two agreeing frames confirm', () {
    final c = TextReadConfirm();
    expect(c.offer(card, at(0)), isNull);
    expect(c.offer(card, at(440)), same(card));
  });

  test('a blurred frame in between no longer starts over', () {
    final c = TextReadConfirm();
    c.offer(card, at(0));
    expect(c.offer(null, at(440)), isNull);
    expect(c.offer(card, at(880)), same(card));
  });

  test('a read older than the window has to be seen again', () {
    final c = TextReadConfirm();
    c.offer(card, at(0));
    c.offer(null, at(1000));
    c.offer(null, at(1600));
    expect(c.offer(card, at(2000)), isNull);
    expect(c.offer(card, at(2400)), same(card));
  });

  test('a different number replaces the candidate', () {
    final c = TextReadConfirm();
    c.offer(card, at(0));
    expect(c.offer(other, at(440)), isNull);
    expect(c.offer(other, at(880)), same(other));
  });
}
