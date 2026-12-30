// lib/update_check.dart — "a newer version is available" check.
//
// Asks GitHub for the newest public release at most once a day and compares
// its version number with this app's. It only ever links to the download
// page; it never downloads or installs anything, sends no personal data,
// and stays silent when offline or when GitHub returns an error.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Must match `version:` in pubspec.yaml (checked by a test).
const String kAppVersion = '0.3.0';

/// Store builds must not link to outside downloads. Build those with
/// `--dart-define=STORE_BUILD=true` to leave the check out.
const bool kUpdateCheckIncluded = !bool.fromEnvironment('STORE_BUILD');

final Uri kReleaseApi = Uri.parse(
    'https://api.github.com/repos/paulmcevoy75/Sympatheia/releases/latest');
final Uri kReleasePage =
    Uri.parse('https://github.com/paulmcevoy75/Sympatheia/releases/latest');

/// 'v1.2.3', '1.2' or '1.2.3+4' → [1, 2, 3]. Null for anything else,
/// including the old rolling 'latest' tag.
List<int>? parseVersion(String s) {
  final m = RegExp(r'^v?(\d{1,6})\.(\d{1,6})(?:\.(\d{1,6}))?(?:\+\d+)?$')
      .firstMatch(s.trim());
  if (m == null) return null;
  return [int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3] ?? '0')];
}

bool isNewer(String candidate, String current) {
  final a = parseVersion(candidate), b = parseVersion(current);
  if (a == null || b == null) return false;
  for (int i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// The newest release's tag, or null on any problem.
Future<String?> fetchLatestTag() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    return await _fetchTag(client).timeout(const Duration(seconds: 20));
  } catch (_) {
    return null; // offline, rate-limited, bad reply: stay silent
  } finally {
    client.close(force: true);
  }
}

Future<String?> _fetchTag(HttpClient client) async {
  final req = await client.getUrl(kReleaseApi);
  req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
  final res = await req.close();
  if (res.statusCode != HttpStatus.ok) return null;
  final body = jsonDecode(await res.transform(utf8.decoder).join());
  final tag = body is Map ? body['tag_name'] : null;
  return tag is String ? tag : null;
}

class UpdateCheck {
  static const Duration interval = Duration(days: 1);

  bool enabled;
  DateTime? lastCheck;
  String? latest; // newest numbered version seen, without the 'v'
  String? dismissed; // version whose note the user closed

  /// Called whenever persisted fields change.
  void Function()? onChanged;

  bool _busy = false;

  UpdateCheck(
      {this.enabled = true, this.lastCheck, this.latest, this.dismissed});

  bool due(DateTime now) {
    if (!enabled || _busy) return false;
    final last = lastCheck;
    // A clock set back must not block checks for ever.
    return last == null ||
        now.isBefore(last) ||
        now.difference(last) >= interval;
  }

  /// The version to tell the user about, or null.
  String? get notice {
    final v = latest;
    if (!enabled || v == null || v == dismissed) return null;
    return isNewer(v, kAppVersion) ? v : null;
  }

  /// Checks if a day has passed. Failed attempts count too, so GitHub is
  /// never asked more than once a day.
  Future<void> run(DateTime now,
      {Future<String?> Function() fetch = fetchLatestTag}) async {
    if (!due(now)) return;
    _busy = true;
    lastCheck = now;
    onChanged?.call();
    try {
      final tag = await fetch();
      if (tag != null && parseVersion(tag) != null) {
        latest = tag.trim().replaceFirst('v', '');
        onChanged?.call();
      }
    } catch (_) {
      // stay silent
    } finally {
      _busy = false;
    }
  }

  void dismiss() {
    dismissed = latest;
    onChanged?.call();
  }

  void setEnabled(bool v) {
    enabled = v;
    onChanged?.call();
  }

  String toJson() => jsonEncode({
        'enabled': enabled,
        'lastCheck': lastCheck?.millisecondsSinceEpoch,
        'latest': latest,
        'dismissed': dismissed,
      });

  factory UpdateCheck.fromJson(String? s) {
    if (s == null) return UpdateCheck();
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      final ms = m['lastCheck'] as int?;
      return UpdateCheck(
        enabled: (m['enabled'] as bool?) ?? true,
        lastCheck: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
        latest: m['latest'] as String?,
        dismissed: m['dismissed'] as String?,
      );
    } catch (_) {
      return UpdateCheck();
    }
  }
}
