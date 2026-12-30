// Tests for the GitHub update check (no network used).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sympatheia/update_check.dart';

void main() {
  final now = DateTime(2027, 1, 1, 12);

  test('kAppVersion matches pubspec.yaml', () {
    final m = RegExp(r'^version:\s*([\d.]+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync());
    expect(m![1], kAppVersion);
  });

  test('versions compare as numbers', () {
    expect(isNewer('v0.10.0', '0.9.0'), isTrue);
    expect(isNewer('0.3', '0.3.0'), isFalse);
    expect(isNewer('0.2.9', '0.3.0'), isFalse);
    expect(isNewer('1.0.0+7', '0.99.99'), isTrue);
    expect(isNewer('latest', '0.3.0'), isFalse);
    expect(isNewer('v1.0.0-beta', '0.3.0'), isFalse);
  });

  test('checks at most once a day, even after a failure', () async {
    final u = UpdateCheck();
    int calls = 0;
    Future<String?> fail() async {
      calls++;
      throw const SocketException('offline');
    }

    await u.run(now, fetch: fail);
    await u.run(now.add(const Duration(hours: 23)), fetch: fail);
    expect(calls, 1);
    await u.run(now.add(const Duration(hours: 24)), fetch: fail);
    expect(calls, 2);
    expect(u.notice, isNull);
  });

  test('newer release gives a notice until dismissed', () async {
    final u = UpdateCheck();
    await u.run(now, fetch: () async => 'v99.0.0');
    expect(u.notice, '99.0.0');
    u.dismiss();
    expect(u.notice, isNull);
    await u.run(now.add(const Duration(days: 2)), fetch: () async => 'v99.1.0');
    expect(u.notice, '99.1.0');
  });

  test('un-numbered "latest" tag and the same version mean no update', () async {
    final u = UpdateCheck();
    await u.run(now, fetch: () async => 'latest');
    expect(u.notice, isNull);
    await u.run(now.add(const Duration(days: 2)),
        fetch: () async => 'v$kAppVersion');
    expect(u.notice, isNull);
  });

  test('off switch stops checks and hides the notice', () async {
    final u = UpdateCheck(latest: '99.0.0')..setEnabled(false);
    expect(u.notice, isNull);
    await u.run(now, fetch: () async => fail('must not ask GitHub'));
    expect(u.lastCheck, isNull);
  });

  test('saved state round-trips', () {
    final u = UpdateCheck.fromJson(UpdateCheck(
            enabled: false, lastCheck: now, latest: '1.2.3', dismissed: '1.2.3')
        .toJson());
    expect(u.enabled, isFalse);
    expect(u.lastCheck, now);
    expect(u.latest, '1.2.3');
    expect(u.dismissed, '1.2.3');
    expect(UpdateCheck.fromJson('garbage').enabled, isTrue);
  });
}
