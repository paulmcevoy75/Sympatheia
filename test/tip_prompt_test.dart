// Tests for when the tip card may appear.
import 'package:flutter_test/flutter_test.dart';
import 'package:sympatheia/tip_prompt.dart';

/// Plays for [play], then stays quiet for [quiet], one tick per second.
/// Returns true if the card was asked for.
bool session(TipPrompt t, DateTime start,
    {Duration play = const Duration(minutes: 3),
    Duration quiet = const Duration(seconds: 10)}) {
  var shown = false;
  for (int s = 0; s <= play.inSeconds; s++) {
    shown |= t.tick(playing: true, now: start.add(Duration(seconds: s)));
  }
  final end = start.add(play);
  for (int s = 1; s <= quiet.inSeconds; s++) {
    shown |= t.tick(playing: false, now: end.add(Duration(seconds: s)));
  }
  return shown;
}

void main() {
  final day1 = DateTime(2027, 1, 1, 18);
  DateTime day(int n) => day1.add(Duration(days: n));

  test('not shown before 5 days of use', () {
    final t = TipPrompt();
    for (int d = 0; d < 4; d++) {
      expect(session(t, day(d)), isFalse);
    }
    expect(t.useDays, 4);
  });

  test('shown after a good stretch on the 5th day, once per run', () {
    final t = TipPrompt();
    for (int d = 0; d < 4; d++) {
      session(t, day(d));
    }
    expect(session(t, day(4)), isTrue);
    expect(session(t, day(4).add(const Duration(hours: 1))), isFalse);
  });

  test('never while playing, never at startup, not after a short stretch', () {
    final t = TipPrompt(useDays: 9);
    // Startup with silence: nothing.
    for (int s = 0; s < 30; s++) {
      expect(t.tick(playing: false, now: day(0).add(Duration(seconds: s))), isFalse);
    }
    // A 20 s noodle then quiet: nothing.
    expect(session(t, day(0).add(const Duration(minutes: 1)),
        play: const Duration(seconds: 20)), isFalse);
  });

  test('two days of use are not counted on one day', () {
    final t = TipPrompt();
    session(t, day(0));
    session(t, day(0).add(const Duration(hours: 2)));
    expect(t.useDays, 1);
  });

  test('maybe later waits about 2 months; the other buttons stop it', () {
    final t = TipPrompt(useDays: 9)..maybeLater(day(0));
    expect(t.eligible(day(30)), isFalse);
    expect(t.eligible(day(61)), isTrue);
    t.stopForGood();
    expect(t.eligible(day(400)), isFalse);
  });

  test('saved state round-trips', () {
    final t = TipPrompt(useDays: 3, lastUseDay: '2027-01-03', stopped: true)
      ..snoozedUntil = day(5);
    final u = TipPrompt.fromJson(t.toJson());
    expect(u.useDays, 3);
    expect(u.lastUseDay, '2027-01-03');
    expect(u.snoozedUntil, day(5));
    expect(u.stopped, isTrue);
    expect(TipPrompt.fromJson('garbage').useDays, 0);
  });

  test('link carries the amount', () {
    expect(tipUri(10).toString(), 'https://paypal.me/paulmcevoyguitars/10USD');
    expect(tipUri().toString(), 'https://paypal.me/paulmcevoyguitars');
  });
}
