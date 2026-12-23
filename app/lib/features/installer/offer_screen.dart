import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/brand.dart';
import '../../app/localization/l10n.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/widgets/responsive.dart';
import 'service_section.dart' show diagnosticsSharerProvider;

/// One line of the installer's price list.
@immutable
class PriceItem {
  const PriceItem(this.name, this.price);

  final String name;
  final double price;

  Map<String, Object?> toJson() => {'name': name, 'price': price};
}

/// The installer's own prices (kept on this phone): devices, the server,
/// an hour of work, the monthly maintenance. Nothing is filled in for
/// them: prices are theirs to set.
@immutable
class PriceList {
  const PriceList({
    this.items = const [],
    this.hourly = 0,
    this.monthly = 0,
    this.currency = 'RSD',
  });

  final List<PriceItem> items;
  final double hourly;
  final double monthly;
  final String currency;

  PriceList copyWith({
    List<PriceItem>? items,
    double? hourly,
    double? monthly,
    String? currency,
  }) => PriceList(
    items: items ?? this.items,
    hourly: hourly ?? this.hourly,
    monthly: monthly ?? this.monthly,
    currency: currency ?? this.currency,
  );

  Map<String, Object?> toJson() => {
    'items': [for (final i in items) i.toJson()],
    'hourly': hourly,
    'monthly': monthly,
    'currency': currency,
  };

  static PriceList fromJson(Map<String, Object?>? j) => j == null
      ? const PriceList()
      : PriceList(
          items: [
            if (j['items'] case final List<Object?> list)
              for (final i in list)
                if (i case {'name': final String n, 'price': final num p})
                  PriceItem(n, p.toDouble()),
          ],
          hourly: (j['hourly'] as num?)?.toDouble() ?? 0,
          monthly: (j['monthly'] as num?)?.toDouble() ?? 0,
          currency: j['currency'] is String ? j['currency']! as String : 'RSD',
        );
}

class PriceListController extends Notifier<PriceList> {
  static const _key = 'installer.priceList';

  @override
  PriceList build() =>
      PriceList.fromJson(ref.watch(appPreferencesProvider).readJson(_key));

  Future<void> set(PriceList list) async {
    state = list;
    await ref.read(appPreferencesProvider).writeJson(_key, list.toJson());
  }
}

final priceListProvider = NotifierProvider<PriceListController, PriceList>(
  PriceListController.new,
);

/// The offer as text to send: lines with quantities, the work, the total
/// once, and the maintenance per month.
String offerText(
  AppLocalizations l10n, {
  required PriceList prices,
  required Map<String, int> quantities,
  required double hours,
  required String client,
  required DateTime date,
  required String installer,
}) {
  final locale = l10n.localeName;
  final money = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: 0,
  );
  String m(double v) => '${money.format(v)} ${prices.currency}';
  final lines = [
    for (final i in prices.items)
      if ((quantities[i.name] ?? 0) > 0) (i, quantities[i.name]!),
  ];
  final work = hours * prices.hourly;
  final total = lines.fold<double>(0, (a, l) => a + l.$1.price * l.$2) + work;
  return [
    client.isEmpty ? l10n.offerTitle : l10n.offerHeading(client),
    DateFormat.yMd(locale).format(date),
    '',
    for (final (i, q) in lines)
      '- ${i.name}: $q × ${m(i.price)} = ${m(i.price * q)}',
    if (hours > 0)
      '- ${l10n.offerWork}: ${NumberFormat.decimalPattern(locale).format(hours)} h × ${m(prices.hourly)} = ${m(work)}',
    '',
    l10n.offerTotal(m(total)),
    if (prices.monthly > 0) l10n.offerMonthly(m(prices.monthly)),
    '',
    l10n.offerValid,
    installer,
  ].join('\n');
}

Future<void> showOffer(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const OfferScreen()));

/// A quote for a new home, from the installer's own price list.
class OfferScreen extends ConsumerStatefulWidget {
  const OfferScreen({super.key});

  @override
  ConsumerState<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends ConsumerState<OfferScreen> {
  final Map<String, int> _qty = {};
  double _hours = 0;
  final _client = TextEditingController();

  @override
  void dispose() {
    _client.dispose();
    super.dispose();
  }

  Future<void> _editPrices() async {
    final result = await showDialog<PriceList>(
      context: context,
      builder: (_) => _PriceListDialog(list: ref.read(priceListProvider)),
    );
    if (result != null) await ref.read(priceListProvider.notifier).set(result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final prices = ref.watch(priceListProvider);
    final money = NumberFormat.decimalPatternDigits(
      locale: l10n.localeName,
      decimalDigits: 0,
    );
    final text = offerText(
      l10n,
      prices: prices,
      quantities: _qty,
      hours: _hours,
      client: _client.text.trim(),
      date: clock.now(),
      installer: Brand.support.isEmpty
          ? Brand.name(l10n)
          : '${Brand.name(l10n)} · ${Brand.support}',
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.offerTitle),
        actions: [
          IconButton(
            key: const Key('offerPrices'),
            tooltip: l10n.offerPrices,
            onPressed: _editPrices,
            icon: const Icon(Icons.price_change_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ConstrainedContent(
            maxWidth: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('offerClient'),
                  controller: _client,
                  decoration: InputDecoration(labelText: l10n.contractClient),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                if (prices.items.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.price_change_outlined),
                      title: Text(l10n.offerNoPrices),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _editPrices,
                    ),
                  ),
                for (final i in prices.items)
                  ListTile(
                    key: ValueKey('offerItem-${i.name}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(i.name),
                    subtitle: Text(
                      '${money.format(i.price)} ${prices.currency}',
                    ),
                    trailing: _Stepper(
                      value: _qty[i.name] ?? 0,
                      label: i.name,
                      onChanged: (v) => setState(() => _qty[i.name] = v),
                    ),
                  ),
                if (prices.hourly > 0)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.offerWork),
                    subtitle: Text(
                      '${money.format(prices.hourly)} ${prices.currency}/h',
                    ),
                    trailing: _Stepper(
                      value: _hours.round(),
                      label: l10n.offerWork,
                      onChanged: (v) => setState(() => _hours = v.toDouble()),
                    ),
                  ),
                const SizedBox(height: 16),
                Card.outlined(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      text,
                      key: const Key('offerText'),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.icon(
                    key: const Key('offerSend'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await ref.read(diagnosticsSharerProvider)(
                          l10n.offerTitle,
                          text,
                        );
                      } on Object {
                        await Clipboard.setData(ClipboardData(text: text));
                        messenger.showSnackBar(
                          SnackBar(content: Text(l10n.serviceCopied)),
                        );
                      }
                    },
                    icon: const Icon(Icons.send_outlined),
                    label: Text(l10n.offerSend),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final int value;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: l10n.offerLess(label),
          onPressed: value > 0 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          key: ValueKey('offerMore-$label'),
          tooltip: l10n.offerMore(label),
          onPressed: () => onChanged(value + 1),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

/// The price list as editable lines: "name; price", one per line.
class _PriceListDialog extends StatefulWidget {
  const _PriceListDialog({required this.list});

  final PriceList list;

  @override
  State<_PriceListDialog> createState() => _PriceListDialogState();
}

class _PriceListDialogState extends State<_PriceListDialog> {
  late final _items = TextEditingController(
    text: [
      for (final i in widget.list.items)
        '${i.name}; ${i.price.toStringAsFixed(0)}',
    ].join('\n'),
  );
  late final _hourly = TextEditingController(
    text: widget.list.hourly > 0 ? widget.list.hourly.toStringAsFixed(0) : '',
  );
  late final _monthly = TextEditingController(
    text: widget.list.monthly > 0 ? widget.list.monthly.toStringAsFixed(0) : '',
  );
  late final _currency = TextEditingController(text: widget.list.currency);

  @override
  void dispose() {
    for (final c in [_items, _hourly, _monthly, _currency]) {
      c.dispose();
    }
    super.dispose();
  }

  static double _n(String t) =>
      double.tryParse(t.trim().replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.offerPrices),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            TextField(
              key: const Key('offerPriceLines'),
              controller: _items,
              minLines: 5,
              maxLines: 12,
              decoration: InputDecoration(
                labelText: l10n.offerPriceLines,
                helperText: l10n.offerPriceLinesHint,
                helperMaxLines: 3,
              ),
            ),
            TextField(
              key: const Key('offerHourly'),
              controller: _hourly,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l10n.offerHourly),
            ),
            TextField(
              key: const Key('offerMonthlyField'),
              controller: _monthly,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l10n.offerMonthlyLabel),
            ),
            TextField(
              controller: _currency,
              decoration: InputDecoration(labelText: l10n.contractCurrency),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('offerPricesSave'),
          onPressed: () => Navigator.of(context).pop(
            PriceList(
              items: [
                for (final line in _items.text.split('\n'))
                  if (line.contains(';') &&
                      line.split(';').first.trim().isNotEmpty)
                    PriceItem(
                      line.split(';').first.trim(),
                      _n(line.split(';').last),
                    ),
              ],
              hourly: _n(_hourly.text),
              monthly: _n(_monthly.text),
              currency: _currency.text.trim().isEmpty
                  ? 'RSD'
                  : _currency.text.trim(),
            ),
          ),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
