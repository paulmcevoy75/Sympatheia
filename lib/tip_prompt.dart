// lib/tip_prompt.dart — when to show the small "leave a tip" card.
//
// Pure Dart (no Flutter), so it is unit-testable. The card:
//  - first shows after 5 different days of real use,
//  - only just after a stretch of playing ends (never at startup,
//    never while music is playing),
//  - "Maybe later" waits ~2 months; "Leave a tip" / "Don't ask again"
//    stop it for good.
// The app only opens a PayPal link in the browser; it never handles money.

import 'dart:convert';

const String kTipBaseUrl = 'https://paypal.me/paulmcevoyguitars';
const List<int> kTipAmounts = [5, 10, 20];

Uri tipUri([int? amountUsd]) =>
    Uri.parse(amountUsd == null ? kTipBaseUrl : '$kTipBaseUrl/${amountUsd}USD');

class TipPrompt {
  static const int daysNeeded = 5;
  static const Duration dayUse = Duration(minutes: 2); // playing to count a day
  static const Duration goodStretch = Duration(minutes: 1); // "finished well"
  static const Duration quietAfter = Duration(seconds: 4);
  static const Duration snooze = Duration(days: 60);

  int useDays;
  String? lastUseDay; // yyyy-mm-dd of the last counted day
  DateTime? snoozedUntil;
  bool stopped;

  // Runtime only.
  Duration _playedToday = Duration.zero;
  String? _today;
  DateTime? _stretchStart;
  DateTime? _lastPlaying;
  DateTime? _lastTick;
  bool _pendingStretchEnd = false;
  bool _shownThisRun = false;

  /// Called whenever persisted fields change.
  void Function()? onChanged;

  TipPrompt({this.useDays = 0, this.lastUseDay, this.snoozedUntil, this.stopped = false});

  static String _day(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  bool eligible(DateTime now) =>
      !stopped &&
      useDays >= daysNeeded &&
      (snoozedUntil == null || !now.isBefore(snoozedUntil!));

  /// Feed this about once a second. Returns true when the card should
  /// appear now (just after a good stretch of playing has ended).
  bool tick({required bool playing, required DateTime now}) {
    final today = _day(now);
    if (_today != today) {
      _today = today;
      _playedToday = Duration.zero;
    }
    final dt = _lastTick == null ? Duration.zero : now.difference(_lastTick!);
    _lastTick = now;

    if (playing) {
      // Gaps over 5 s (app in background, etc.) don't count as playing.
      if (dt > Duration.zero && dt < const Duration(seconds: 5)) {
        _playedToday += dt;
      }
      _stretchStart ??= now;
      _lastPlaying = now;
      _pendingStretchEnd = false;
      if (_playedToday >= dayUse && lastUseDay != today) {
        lastUseDay = today;
        useDays++;
        onChanged?.call();
      }
      return false;
    }

    // Not playing: did a good stretch just end?
    if (_stretchStart != null && _lastPlaying != null) {
      if (_lastPlaying!.difference(_stretchStart!) >= goodStretch) {
        _pendingStretchEnd = true;
      }
      if (now.difference(_lastPlaying!) >= quietAfter) {
        _stretchStart = null; // stretch is over either way
      }
    }
    if (_pendingStretchEnd &&
        _lastPlaying != null &&
        now.difference(_lastPlaying!) >= quietAfter) {
      _pendingStretchEnd = false;
      if (!_shownThisRun && eligible(now)) {
        _shownThisRun = true;
        return true;
      }
    }
    return false;
  }

  void maybeLater(DateTime now) {
    snoozedUntil = now.add(snooze);
    onChanged?.call();
  }

  /// "Leave a tip" and "Don't ask again" both stop the card for good.
  void stopForGood() {
    stopped = true;
    onChanged?.call();
  }

  String toJson() => jsonEncode({
        'useDays': useDays,
        'lastUseDay': lastUseDay,
        'snoozedUntil': snoozedUntil?.millisecondsSinceEpoch,
        'stopped': stopped,
      });

  factory TipPrompt.fromJson(String? s) {
    if (s == null) return TipPrompt();
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      final snoozeMs = m['snoozedUntil'] as int?;
      return TipPrompt(
        useDays: (m['useDays'] as int?) ?? 0,
        lastUseDay: m['lastUseDay'] as String?,
        snoozedUntil:
            snoozeMs == null ? null : DateTime.fromMillisecondsSinceEpoch(snoozeMs),
        stopped: (m['stopped'] as bool?) ?? false,
      );
    } catch (_) {
      return TipPrompt();
    }
  }
}
