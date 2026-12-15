import 'package:flutter/material.dart';

/// Chips are card-white, made for the linen page. Inside a white card,
/// sheet or dialog that would leave only their words: here they get the
/// quieter oat fill, so an unselected choice still looks like a button.
class CardChips extends StatelessWidget {
  const CardChips({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ChipTheme(
    data: ChipTheme.of(
      context,
    ).copyWith(backgroundColor: Theme.of(context).colorScheme.surfaceContainer),
    child: child,
  );
}
