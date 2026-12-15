import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/l10n.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/presentation/device_presentation.dart';
import '../application/household_providers.dart';

/// Round photo (or initials) of a household member with a home badge.
/// Members who are away are shown dimmed.
class PersonAvatar extends ConsumerWidget {
  const PersonAvatar({super.key, required this.personId, this.size = 52});

  final String personId;
  final double size;

  /// White initials keep 4.5:1 on each of these.
  static const _palette = [
    Color(0xFF2C5FD0),
    Color(0xFF8A43C0),
    Color(0xFF177A3C),
    Color(0xFFB8430F),
    Color(0xFF0D7280),
    Color(0xFFBE2A5E),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = ref.watch(deviceProvider(personId));
    if (person == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final home = person.state.isActive == true;
    final path = person.metadata.picturePath;
    final bytes = path == null
        ? null
        : ref.watch(entityImageProvider(path)).value;
    final initials = person.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    final color = _palette[person.id.hashCode.abs() % _palette.length];
    final status = DevicePresentation.status(l10n, person);
    final badge = size * 0.38;
    final scheme = Theme.of(context).colorScheme;
    // Away: a pale fill with dark initials, rather than everything faded
    // until the letters cannot be read.
    final faded = !home && bytes == null;

    return Tooltip(
      message: '${person.name}: $status',
      child: Semantics(
        label: '${person.name}, $status',
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: size + 4,
          child: Stack(
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: home || bytes == null ? 1 : 0.55,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: faded
                          ? Color.alphaBlend(
                              color.withValues(alpha: 0.18),
                              scheme.surfaceContainerHigh,
                            )
                          : color,
                      border: Border.all(color: Colors.white, width: 2),
                      image: bytes == null
                          ? null
                          : DecorationImage(
                              image: ResizeImage(
                                MemoryImage(bytes),
                                width:
                                    (size *
                                            MediaQuery.devicePixelRatioOf(
                                              context,
                                            ))
                                        .round(),
                              ),
                              fit: BoxFit.cover,
                            ),
                    ),
                    alignment: Alignment.center,
                    child: bytes != null
                        ? null
                        : Text(
                            initials,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: faded
                                      ? scheme.onSurface
                                      : Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: size * 0.36,
                                ),
                          ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: badge,
                  height: badge,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // Fixed colours: white icon must stay readable in
                    // both themes and on glass.
                    color: home
                        ? const Color(0xFF1B8A45)
                        : const Color(0xFF7B7570),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Icon(
                    home ? Icons.home_rounded : Icons.near_me_outlined,
                    size: badge * 0.62,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
