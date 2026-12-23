import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/l10n.dart';
import '../../../core/security/pin_hasher.dart';
import '../../devices/application/device_providers.dart';
import '../application/kiosk_controller.dart';
import '../application/kiosk_people.dart';

/// What the PIN field says after [check]; `null` when it was right.
String? pinError(AppLocalizations l10n, PinCheck check, Duration? locked) =>
    switch (check) {
      PinCheck.accepted => null,
      PinCheck.wrong => l10n.kioskWrongPin,
      PinCheck.lockedOut => l10n.kioskLockedOut(
        (locked ?? const Duration(seconds: 30)).inSeconds + 1,
      ),
    };

/// Asks for the PIN and leaves kiosk mode when it matches. Without a
/// configured PIN it exits immediately. Returns `true` on exit.
Future<bool> showKioskExitDialog(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(kioskActiveProvider.notifier);
  if (!ref.read(kioskSettingsProvider).hasPin) {
    await controller.tryExit('');
    return true;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => PinEntryDialog(
      title: context.l10n.kioskEnterPin,
      onSubmit: (pin) async {
        final l10n = context.l10n;
        return pinError(
          l10n,
          await controller.tryExit(pin),
          controller.remainingLockout,
        );
      },
    ),
  );
  return ok ?? false;
}

/// Before something only grown-ups may do on the wall panel (unlocking a
/// door, disarming): asks for the panel's PIN or a household member's own
/// PIN, when any is set; does not leave kiosk mode. Members without a PIN
/// (children) cannot. Returns `true` when allowed.
Future<bool> confirmKioskPin(BuildContext context, WidgetRef ref) async {
  if (!ref.read(kioskCriticalPinRequiredProvider)) return true;
  final controller = ref.read(kioskActiveProvider.notifier);
  final user = ref.read(kioskUserProvider);
  final name = user == null ? null : ref.read(deviceProvider(user))?.name;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => PinEntryDialog(
      title: name == null
          ? context.l10n.kioskEnterPin
          : context.l10n.kioskPersonEnterPin(name),
      helper: context.l10n.kioskCriticalPinHint,
      onSubmit: (pin) async {
        final l10n = context.l10n;
        final (check, person) = await controller.verifyCriticalPin(pin);
        // A member's PIN also tells the panel who is there.
        if (person != null) {
          ref.read(kioskUserProvider.notifier).select(person);
        }
        return pinError(l10n, check, controller.remainingLockout);
      },
    ),
  );
  return ok ?? false;
}

/// Asks for a new PIN twice and stores it with [save] (the panel's PIN
/// by default). Returns `true` when saved.
Future<bool> showSetPinDialog(
  BuildContext context,
  WidgetRef ref, {
  String? title,
  Future<void> Function(String pin)? save,
}) async {
  final l10n = context.l10n;
  String? first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => PinEntryDialog(
      title: title ?? l10n.kioskSetPin,
      helper: l10n.kioskPinHint,
      onSubmit: (pin) async {
        if (!PinHasher.validPin.hasMatch(pin)) return l10n.kioskPinInvalid;
        first = pin;
        return null;
      },
    ),
  );
  if (ok != true || first == null || !context.mounted) return false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => PinEntryDialog(
      title: l10n.kioskPinConfirm,
      onSubmit: (pin) async {
        if (pin != first) return l10n.kioskPinMismatch;
        if (save != null) {
          await save(pin);
        } else {
          await ref.read(kioskSettingsProvider.notifier).setPin(pin);
        }
        return null;
      },
    ),
  );
  return confirmed ?? false;
}

/// Digit-only, obscured PIN field. [onSubmit] returns an error message, or
/// `null` to close the dialog with `true`.
class PinEntryDialog extends StatefulWidget {
  const PinEntryDialog({
    super.key,
    required this.title,
    required this.onSubmit,
    this.helper,
  });

  final String title;
  final String? helper;
  final Future<String?> Function(String pin) onSubmit;

  @override
  State<PinEntryDialog> createState() => _PinEntryDialogState();
}

class _PinEntryDialogState extends State<PinEntryDialog> {
  final _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller
      ..clear()
      ..dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await widget.onSubmit(_controller.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    _controller.clear();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  static const _maxLength = 8;

  void _key(String digit) {
    if (_busy || _controller.text.length >= _maxLength) return;
    HapticFeedback.selectionClick().ignore();
    _controller.text += digit;
    if (_error != null) setState(() => _error = null);
  }

  void _backspace() {
    final text = _controller.text;
    if (_busy || text.isEmpty) return;
    HapticFeedback.selectionClick().ignore();
    _controller.text = text.substring(0, text.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.pin_outlined),
      title: Text(widget.title),
      content: SizedBox(
        width: 296,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('pinField'),
              controller: _controller,
              autofocus: true,
              obscureText: true,
              // Large keys of our own; a real keyboard still works.
              keyboardType: TextInputType.none,
              showCursor: false,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(_maxLength),
              ],
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, letterSpacing: 12),
              decoration: InputDecoration(
                helperText: widget.helper,
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            PinPad(onDigit: _key, onBackspace: _backspace),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('pinSubmit'),
          onPressed: _busy ? null : _submit,
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}

/// Digits big enough to hit standing at a wall panel. Not read back by
/// colour or position: a press looks the same for every digit.
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.onDigit, required this.onBackspace});

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget cell({String? digit}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          height: 60,
          child: digit == null
              ? IconButton(
                  key: const Key('pinBackspace'),
                  tooltip: MaterialLocalizations.of(context)
                      .deleteButtonTooltip,
                  onPressed: onBackspace,
                  icon: const Icon(Icons.backspace_outlined),
                )
              : FilledButton.tonal(
                  key: ValueKey('pinKey-$digit'),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => onDigit(digit),
                  child: Text(
                    digit,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in ['123', '456', '789'])
          Row(children: [for (final d in row.split('')) cell(digit: d)]),
        Row(
          children: [
            const Expanded(child: SizedBox()),
            cell(digit: '0'),
            cell(),
          ],
        ),
      ],
    );
  }
}
