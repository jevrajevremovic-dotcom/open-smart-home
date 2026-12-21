import 'dart:io';

import 'package:osh_hub/hub.dart';

/// Settings come from the environment (see README.md):
/// OSH_HUB_DATA, OSH_HUB_WEB, OSH_HUB_HOST, OSH_HUB_PORT, OSH_HUB_NAME,
/// OSH_HUB_POLL_SECONDS, OSH_HUB_SECURE_COOKIES, OSH_HUB_URL, OSH_HUB_LANG.
Future<void> main() async {
  final env = Platform.environment;
  final data = Directory(env['OSH_HUB_DATA'] ?? 'data');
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
