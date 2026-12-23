import 'dart:io';

import 'package:osh_hub/hub.dart';

/// Settings come from the environment (see README.md):
/// OSH_HUB_DATA, OSH_HUB_WEB, OSH_HUB_HOST, OSH_HUB_PORT, OSH_HUB_NAME,
/// OSH_HUB_POLL_SECONDS, OSH_HUB_SECURE_COOKIES, OSH_HUB_URL, OSH_HUB_LANG,
/// OSH_HUB_TRUST_PROXY, OSH_HUB_BACKUP_DIR, OSH_HUB_PING_URL,
/// OSH_HUB_CLIENT_PORT, OSH_HUB_CLIENT_URL.
///
/// `hub healthcheck` asks the running hub whether it is well;
/// `hub restore <file>` brings a backup back (the hub must be stopped).
Future<void> main(List<String> args) async {
  final env = Platform.environment;
  final data = Directory(env['OSH_HUB_DATA'] ?? 'data');
  switch (args) {
    case ['healthcheck']:
      exit(await _healthy(env['OSH_HUB_PORT'] ?? '8180') ? 0 : 1);
    case ['restore', final file]:
      exit(await _restore(File(file), data, env['OSH_HUB_BACKUP_PASSWORD']));
    case [_, ...]:
      stderr.writeln('Usage: hub [healthcheck | restore <file>]');
      exit(64);
  }
  final poll = int.tryParse(env['OSH_HUB_POLL_SECONDS'] ?? '') ?? 120;
  final config = HubConfig(
    dataDir: data,
    webDir: Directory(env['OSH_HUB_WEB'] ?? 'web'),
    host: env['OSH_HUB_HOST'] ?? '127.0.0.1',
    port: int.tryParse(env['OSH_HUB_PORT'] ?? '') ?? 8180,
    name: env['OSH_HUB_NAME'] ?? 'Open Smart Home',
    pollEvery: Duration(seconds: poll < 30 ? 30 : poll),
    baseUrl: env['OSH_HUB_URL'],
    lang: env['OSH_HUB_LANG'] == 'en' ? 'en' : 'sr',
    trustProxy: env['OSH_HUB_TRUST_PROXY'] == 'true',
    backupDir: switch (env['OSH_HUB_BACKUP_DIR']) {
      final dir? when dir.isNotEmpty => Directory(dir),
      _ => null,
    },
    clientPort: int.tryParse(env['OSH_HUB_CLIENT_PORT'] ?? ''),
    clientUrl: switch (env['OSH_HUB_CLIENT_URL']) {
      final url? when url.isNotEmpty => url,
      _ => null,
    },
    pingUrl: switch (Uri.tryParse(env['OSH_HUB_PING_URL'] ?? '')) {
      final url? when url.isScheme('https') || url.isScheme('http') => url,
      _ => null,
    },
    secureCookies: switch (env['OSH_HUB_SECURE_COOKIES']) {
      'true' => true,
      'false' => false,
      _ => null,
    },
  );
  final store = HubStore(File('${data.path}/hub.json'));
  await store.load();
  final sealer = await TokenSealer.fromFile(File('${data.path}/hub.key'));
  final hub = Hub(config, store: store, sealer: sealer);
  await hub.start();
  stdout.writeln(
    'Open Smart Home hub: http://${config.host}:${hub.port} '
    '(${store.homes.length} homes, ${store.users.length} users)',
  );
  if (hub.setupCode != null) {
    stdout.writeln(
      'No users yet. Open the hub and create the first administrator '
      'with this one-time code: ${hub.setupCode}',
    );
  }
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) async {
      await hub.stop();
      exit(0);
    });
  }
}

Future<bool> _healthy(String port) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final req = await client.getUrl(
      Uri.parse('http://127.0.0.1:$port/healthz'),
    );
    return (await req.close()).statusCode == 200;
  } on Object {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// The password comes from the environment or is typed in (not shown).
Future<int> _restore(File file, Directory data, String? password) async {
  var secret = password ?? '';
  if (secret.isEmpty) {
    stdout.write('Backup password: ');
    final terminal = stdin.hasTerminal;
    if (terminal) stdin.echoMode = false;
    secret = stdin.readLineSync() ?? '';
    if (terminal) stdin.echoMode = true;
    stdout.writeln();
  }
  try {
    await HubBackup.restore(file, secret, data);
  } on BackupException catch (e) {
    stderr.writeln(switch (e.code) {
      'wrong_password' => 'Wrong password (or a damaged file).',
      _ => 'This is not a hub backup.',
    });
    return 1;
  } on FileSystemException catch (e) {
    stderr.writeln('${e.message}: ${e.path}');
    return 1;
  }
  stdout.writeln('Restored into ${data.path}. Start the hub.');
  return 0;
}
