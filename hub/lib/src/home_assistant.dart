import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'health.dart';

/// A Home Assistant call that did not work.
class HaException implements Exception {
  HaException(this.kind, [this.status]);

  final FailureKind kind;
  final int? status;

  @override
  String toString() =>
      'HaException(${kind.name}${status == null ? '' : ', $status'})';
}

/// Home Assistant's documented REST API (`/api/config`, `/api/states`,
/// `/api/services`, `POST /api/services/<domain>/<service>`), with a
/// long-lived access token. Certificates are checked as usual: an invalid
/// one is an error, never accepted.
class HaRestClient {
  HaRestClient({HttpClient? client, this.timeout = const Duration(seconds: 20)})
    : _client = client ?? (HttpClient()..connectionTimeout = timeout);

  final HttpClient _client;
  final Duration timeout;

  /// `http(s)://host[:port]` with no path, or `null` when it is not one.
  static Uri? parseBase(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final path = uri.path.replaceAll(RegExp(r'/+$'), '');
    return uri.replace(path: path);
  }

  Future<Object?> _send(
    Uri base,
    String token,
    String method,
    String path, [
    Object? body,
  ]) async {
    final url = base.replace(path: '${base.path}$path');
    try {
      final request = await _client.openUrl(method, url).timeout(timeout);
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      final status = response.statusCode;
      if (status == 401 || status == 403) {
        throw HaException(FailureKind.auth, status);
      }
      if (status == 404) throw HaException(FailureKind.notFound, status);
      if (status < 200 || status >= 300) {
        throw HaException(FailureKind.server, status);
      }
      return text.isEmpty ? null : jsonDecode(text);
    } on HaException {
      rethrow;
    } on TimeoutException {
      throw HaException(FailureKind.timeout);
    } on HandshakeException {
      throw HaException(FailureKind.tls);
    } on TlsException {
      throw HaException(FailureKind.tls);
    } on SocketException {
      throw HaException(FailureKind.network);
    } on HttpException {
      throw HaException(FailureKind.network);
    } on FormatException {
      throw HaException(FailureKind.server);
    }
  }

  Future<Map<String, Object?>> config(Uri base, String token) async {
    final j = await _send(base, token, 'GET', '/api/config');
    if (j is! Map<String, Object?>) throw HaException(FailureKind.server);
    return j;
  }

  Future<List<Object?>> states(Uri base, String token) async {
    final j = await _send(base, token, 'GET', '/api/states');
    if (j is! List<Object?>) throw HaException(FailureKind.server);
    return j;
  }

  /// `{domain: {service, …}}` of what this Home Assistant offers.
  Future<Map<String, Set<String>>> services(Uri base, String token) async {
    final j = await _send(base, token, 'GET', '/api/services');
    if (j is! List<Object?>) throw HaException(FailureKind.server);
    return {
      for (final d in j)
        if (d case {
          'domain': final String domain,
          'services': final Map<String, Object?> s,
        })
          domain: s.keys.toSet(),
    };
  }

  Future<void> callService(
    Uri base,
    String token,
    String domain,
    String service, [
    Map<String, Object?> data = const {},
  ]) => _send(base, token, 'POST', '/api/services/$domain/$service', data);

  /// Reads one home: its home address first, the remote one when that is
  /// silent (the installer's server is usually not in the client's house).
  Future<HomeHealth> check(
    Uri url,
    Uri? remote,
    String token, {
    required DateTime now,
  }) async {
    Future<HomeHealth> read(Uri base, {required bool viaRemote}) async {
      final config = await this.config(base, token);
      final states = await this.states(base, token);
      return summarizeStates(
        states,
        now: now,
        haVersion: config['version'] as String?,
        viaRemote: viaRemote,
      );
    }

    try {
      return await read(url, viaRemote: false);
    } on HaException catch (e) {
      final network =
          e.kind == FailureKind.network || e.kind == FailureKind.timeout;
      if (remote != null && network) {
        try {
          return await read(remote, viaRemote: true);
        } on HaException catch (e2) {
          return HomeHealth(checkedAt: now, failure: e2.kind);
        }
      }
      return HomeHealth(checkedAt: now, failure: e.kind);
    }
  }

  /// Runs [run] on the home address, or on the remote one when the home
  /// address does not answer.
  Future<T> withAnswering<T>(
    Uri url,
    Uri? remote,
    Future<T> Function(Uri base) run,
  ) async {
    try {
      return await run(url);
    } on HaException catch (e) {
      final network =
          e.kind == FailureKind.network || e.kind == FailureKind.timeout;
      if (remote == null || !network) rethrow;
      return run(remote);
    }
  }

  void close() => _client.close(force: true);
}
