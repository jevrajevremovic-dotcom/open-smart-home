import 'dart:io';

/// Counts wrong passwords and codes. A guesser is stopped at their own
/// address ([perKey] misses in [window]), so they cannot lock the owner of
/// the account out; one address may miss [perAddress] times over all
/// accounts, and one account [perAccount] times from everywhere.
class AttemptLimiter {
  AttemptLimiter({
    this.perKey = 5,
    this.perAddress = 30,
    this.perAccount = 100,
    this.window = const Duration(minutes: 15),
  });

  final int perKey;
  final int perAddress;
  final int perAccount;
  final Duration window;

  final _misses = <String, (int, DateTime)>{};

  List<(String, int)> _keys(String account, String address) => [
    ('k:$account|$address', perKey),
    ('a:$address', perAddress),
    ('u:$account', perAccount),
  ];

  /// Takes one attempt before the slow check, so many requests at once do
  /// not slip past the count. `false`: too many, wait.
  bool take(String account, String address, DateTime now) {
    _misses.removeWhere((_, m) => !now.isBefore(m.$2));
    final keys = _keys(account, address);
    for (final (key, most) in keys) {
      if ((_misses[key]?.$1 ?? 0) >= most) return false;
    }
    for (final (key, _) in keys) {
      _misses[key] = ((_misses[key]?.$1 ?? 0) + 1, now.add(window));
    }
    return true;
  }

  /// The attempt was right: the account's count from here is forgotten and
  /// the shared counts give it back.
  void right(String account, String address) {
    final [(own, _), (from, _), (user, _)] = _keys(account, address);
    _misses.remove(own);
    for (final key in [from, user]) {
      final m = _misses[key];
      if (m == null) continue;
      m.$1 <= 1 ? _misses.remove(key) : _misses[key] = (m.$1 - 1, m.$2);
    }
  }
}

/// Who asks: the last address the proxy added when [trustProxy] (the hub
/// then listens only to that proxy), else the connection's own.
String clientAddress(HttpRequest r, {required bool trustProxy}) {
  if (trustProxy) {
    final forwarded = r.headers['x-forwarded-for']?.lastOrNull
        ?.split(',')
        .last
        .trim();
    if (forwarded != null && InternetAddress.tryParse(forwarded) != null) {
      return forwarded;
    }
  }
  return r.connectionInfo?.remoteAddress.address ?? '';
}
