import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The seven days in one row (1 = Monday), whatever the screen's width:
/// chips would leave Sunday alone on a second line. The short name is
/// shown, the full one is read aloud.
class WeekdayPicker extends StatelessWidget {
  const WeekdayPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.keyPrefix = 'weekday',
  });

  final Set<int> selected;

  /// The day and whether it is now chosen.
  final void Function(int day, bool on) onChanged;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, c) => Row(
        // On a narrow phone the gaps go to the buttons.
        spacing: c.maxWidth >= 7 * 52 ? 4 : 1,
        children: [
          for (var d = 1; d <= 7; d++)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected.contains(d),
                // 2024-01-01 was a Monday.
                label: DateFormat.EEEE(locale).format(DateTime(2024, 1, d)),
                excludeSemantics: true,
                onTap: () => onChanged(d, !selected.contains(d)),
                child: Material(
                  color: selected.contains(d)
                      ? scheme.primaryContainer
                      : scheme.surfaceContainer,
                  shape: StadiumBorder(
                    side: selected.contains(d)
                        ? BorderSide(color: scheme.primary, width: 2)
                        : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('$keyPrefix-$d'),
                    onTap: () => onChanged(d, !selected.contains(d)),
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              DateFormat.E(locale).format(DateTime(2024, 1, d)),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: selected.contains(d)
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
