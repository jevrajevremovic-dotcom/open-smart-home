import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/l10n.dart';
import '../../../core/widgets/responsive.dart';
import '../../authentication/application/session_controller.dart';
import '../../devices/application/device_command_service.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/domain/device_kind.dart';
import '../../devices/presentation/device_grid.dart';
import '../domain/moods.dart';
import '../domain/scene_snapshot.dart';

/// Ready-made moods: try one for ten seconds (the lights then go back to
/// how they were) and keep it as a scene in Home Assistant.
class MoodsScreen extends ConsumerStatefulWidget {
  const MoodsScreen({super.key});

  static const trial = Duration(seconds: 10);

  @override
  ConsumerState<MoodsScreen> createState() => _MoodsScreenState();
}

class _MoodsScreenState extends ConsumerState<MoodsScreen> {
  String? _roomId;
  Mood? _trying;
  Mood? _saving;
  Timer? _timer;

  /// Puts the lights back; kept apart from `ref`, so that it also works
  /// while the screen closes.
  Future<void> Function()? _restore;

  @override
  void dispose() {
    _timer?.cancel();
    final restore = _restore;
    if (restore != null) unawaited(restore().catchError((_) {}));
    super.dispose();
  }

  Future<void> _try(Mood mood, Map<String, Map<String, Object?>> set) async {
    final service = ref.read(deviceCommandServiceProvider);
    if (service == null || _trying != null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    // Only the lights: blinds would still be moving when it is over, and a
    // TV would not find its programme again.
    final lights = [
      for (final d in ref.read(homeSnapshotProvider).devices.values)
        if (d.kind.isLight && set.containsKey(d.sourceId)) d,
    ];
    final before = {for (final d in lights) d.sourceId: sceneEntryFor(d)};
    setState(() => _trying = mood);
    _restore = () => service.applyScene(before);
    try {
      await service.applyScene({
        for (final d in lights) d.sourceId: set[d.sourceId]!,
      });
      // Closed meanwhile: dispose has already put the lights back, maybe
      // before they changed.
      if (!mounted) return await service.applyScene(before);
      _timer = Timer(MoodsScreen.trial, () => unawaited(_back()));
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.moodTryFailed)));
      await _back();
    }
  }

  Future<void> _back() async {
    _timer?.cancel();
    final restore = _restore;
    _restore = null;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await restore?.call();
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.moodBackFailed)));
    }
    if (mounted) setState(() => _trying = null);
  }

  Future<void> _save(
    Mood mood,
    String name,
    Map<String, Map<String, Object?>> set,
  ) async {
    final api = ref.read(homeAssistantApiProvider);
    if (api == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = mood);
    try {
      final id = clock.now().millisecondsSinceEpoch.toString();
      await api.saveScene(id, {'id': id, 'name': name, 'entities': set});
      messenger.showSnackBar(SnackBar(content: Text(l10n.moodSaved(name))));
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.autoSaveFailed)));
    }
    if (mounted) setState(() => _saving = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final devices = ref.watch(homeSnapshotProvider.select((s) => s.devices));
    final lit = {
      for (final d in devices.values)
        if (d.kind.isLight && !d.isAuxiliary) ?d.roomId,
    };
    final rooms = [
      for (final r in ref.watch(roomsProvider))
        if (lit.contains(r.id)) r,
    ];
    // A room with a TV first: that is where films are watched.
    final withTv = {
      for (final d in devices.values)
        if (d.kind == DeviceKind.television) ?d.roomId,
    };
    final room =
        rooms.where((r) => r.id == _roomId).firstOrNull ??
        rooms.where((r) => withTv.contains(r.id)).firstOrNull ??
        rooms.firstOrNull;
    final names = {
      for (final d in devices.values)
        if (d.kind == DeviceKind.scene) d.name,
    };

    Widget card(Mood mood) {
      final (icon, title, text) = switch (mood) {
        Mood.film => (Icons.movie_outlined, l10n.moodFilm, l10n.moodFilmText),
        Mood.relax => (
          Icons.weekend_outlined,
          l10n.moodRelax,
          l10n.moodRelaxText,
        ),
        Mood.bright => (
          Icons.wb_sunny_outlined,
          l10n.moodBright,
          l10n.moodBrightText,
        ),
        Mood.night => (
          Icons.nightlight_outlined,
          l10n.moodNight,
          l10n.moodNightText,
        ),
        Mood.away => (Icons.logout, l10n.moodAway, l10n.moodAwayText),
      };
      final set = moodEntities(mood, devices.values, roomId: room?.id);
      if (set.isEmpty) return const SizedBox.shrink();
      final name = mood.wholeHome ? title : '$title – ${room!.name}';
      final saved = names.contains(name);
      final trying = _trying == mood;
      return Card.outlined(
        key: ValueKey('mood-${mood.name}'),
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: const EdgeInsets.only(left: 12),
                leading: Icon(icon),
                title: Text(title),
                subtitle: Text('$text ${l10n.moodDevices(set.length)}'),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (trying)
                      FilledButton.icon(
                        key: const Key('moodBack'),
                        onPressed: _back,
                        icon: const Icon(Icons.undo),
                        label: Text(l10n.moodBack),
                      )
                    else
                      OutlinedButton.icon(
                        key: ValueKey('moodTry-${mood.name}'),
                        onPressed: _trying != null
                            ? null
                            : () => unawaited(_try(mood, set)),
                        icon: const Icon(Icons.play_arrow),
                        label: Text(l10n.moodTry),
                      ),
                    FilledButton.tonalIcon(
                      key: ValueKey('moodSave-${mood.name}'),
                      onPressed: saved || _saving != null
                          ? null
                          : () => unawaited(_save(mood, name, set)),
                      icon: Icon(saved ? Icons.check : Icons.save_outlined),
                      label: Text(saved ? l10n.moodHave : l10n.moodSaveAsScene),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.moodsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ConstrainedContent(
            maxWidth: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.moodsHint, style: theme.textTheme.bodyMedium),
                if (room != null) ...[
                  SectionHeader(l10n.moodsForRoom),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final r in rooms)
                        ChoiceChip(
                          key: ValueKey('moodRoom-${r.id}'),
                          label: Text(r.name),
                          selected: r.id == room.id,
                          onSelected: _trying != null
                              ? null
                              : (_) => setState(() => _roomId = r.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final m in Mood.values)
                    if (!m.wholeHome) card(m),
                ],
                SectionHeader(l10n.moodsForHome),
                for (final m in Mood.values)
                  if (m.wholeHome) card(m),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
