import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/app_preferences.dart';

/// What was done at a home.
enum ServiceKind { install, visit, remote, repair, other }

/// One entry of a home's service log.
@immutable
class ServiceEntry {
  const ServiceEntry({
    required this.id,
    required this.at,
    required this.kind,
    required this.text,
    this.minutes = 0,
    this.charge,
  });

  final String id;
  final DateTime at;
  final ServiceKind kind;
  final String text;

  /// Time spent, for the report.
  final int minutes;

  /// Billed on top of the subscription (parts, an extra visit).
  final double? charge;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toIso8601String(),
    'kind': kind.name,
    'text': text,
    if (minutes > 0) 'minutes': minutes,
    'charge': ?charge,
  };

  static ServiceEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (j['id'] is! String || at == null || j['text'] is! String) return null;
    return ServiceEntry(
      id: j['id']! as String,
      at: at,
      kind: ServiceKind.values.asNameMap()['${j['kind']}'] ?? ServiceKind.other,
      text: j['text']! as String,
      minutes: (j['minutes'] as num?)?.toInt() ?? 0,
      charge: (j['charge'] as num?)?.toDouble(),
    );
  }
}

/// The installer's agreement with one home's owner. Kept only on the
/// installer's own phone (it is the installer's business data, not the
/// home's), never sent anywhere.
@immutable
class HomeContract {
  const HomeContract({
    this.client = '',
    this.contact = '',
    this.monthlyFee,
    this.currency = 'RSD',
    this.since,
    this.paidUntil,
    this.notes = '',
    this.entries = const [],
  });

  final String client;

  /// Phone or e-mail, as the installer writes it.
  final String contact;

  /// Maintenance subscription per month; `null` = none.
  final double? monthlyFee;
  final String currency;
  final DateTime? since;

  /// The subscription is paid up to (and including) this day.
  final DateTime? paidUntil;
  final String notes;

  /// Newest first.
  final List<ServiceEntry> entries;

  bool get hasSubscription => monthlyFee != null && monthlyFee! > 0;

  /// Paid until a day already past.
  bool overdue(DateTime now) =>
      hasSubscription &&
      paidUntil != null &&
      DateTime(now.year, now.month, now.day).isAfter(paidUntil!);

  HomeContract copyWith({
    String? client,
    String? contact,
    double? Function()? monthlyFee,
    String? currency,
    DateTime? Function()? since,
    DateTime? Function()? paidUntil,
    String? notes,
    List<ServiceEntry>? entries,
  }) => HomeContract(
    client: client ?? this.client,
    contact: contact ?? this.contact,
    monthlyFee: monthlyFee == null ? this.monthlyFee : monthlyFee(),
    currency: currency ?? this.currency,
    since: since == null ? this.since : since(),
    paidUntil: paidUntil == null ? this.paidUntil : paidUntil(),
    notes: notes ?? this.notes,
    entries: entries ?? this.entries,
  );

  Map<String, Object?> toJson() => {
    'client': client,
    'contact': contact,
    'monthlyFee': ?monthlyFee,
    'currency': currency,
    if (since != null) 'since': since!.toIso8601String(),
    if (paidUntil != null) 'paidUntil': paidUntil!.toIso8601String(),
    'notes': notes,
    'entries': [for (final e in entries) e.toJson()],
  };

  static HomeContract fromJson(Object? j) {
    if (j is! Map) return const HomeContract();
    return HomeContract(
      client: j['client'] is String ? j['client']! as String : '',
      contact: j['contact'] is String ? j['contact']! as String : '',
      monthlyFee: (j['monthlyFee'] as num?)?.toDouble(),
      currency: j['currency'] is String ? j['currency']! as String : 'RSD',
      since: DateTime.tryParse('${j['since']}'),
      paidUntil: DateTime.tryParse('${j['paidUntil']}'),
      notes: j['notes'] is String ? j['notes']! as String : '',
      entries: [
        if (j['entries'] case final List<Object?> list)
          for (final e in list) ?ServiceEntry.fromJson(e),
      ]..sort((a, b) => b.at.compareTo(a.at)),
    );
  }
}

/// [paidUntil] moved on by [months] whole months (from today when it is
/// empty or already past): "paid 3 months".
DateTime extendPaid(DateTime? paidUntil, int months, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final from = paidUntil == null || paidUntil.isBefore(today)
      ? today
      : paidUntil;
  // Day clamped, so 31 January + 1 month is 28/29 February.
  final y = from.year + (from.month - 1 + months) ~/ 12;
  final m = (from.month - 1 + months) % 12 + 1;
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, from.day > last ? last : from.day);
}

/// Contracts and service logs per home (server profile id).
class ServiceBook extends Notifier<Map<String, HomeContract>> {
  static const _key = 'installer.serviceBook';

  @override
  Map<String, HomeContract> build() {
    final json = ref.watch(appPreferencesProvider).readJson(_key);
    return {
      for (final MapEntry(:key, :value) in (json ?? const {}).entries)
        key: HomeContract.fromJson(value),
    };
  }

  Future<void> _save() => ref.read(appPreferencesProvider).writeJson(_key, {
    for (final MapEntry(:key, :value) in state.entries) key: value.toJson(),
  });

  Future<void> setContract(String homeId, HomeContract contract) async {
    state = {...state, homeId: contract};
    await _save();
  }

  Future<void> addEntry(String homeId, ServiceEntry entry) async {
    final c = state[homeId] ?? const HomeContract();
    await setContract(
      homeId,
      c.copyWith(
        entries: [entry, ...c.entries]..sort((a, b) => b.at.compareTo(a.at)),
      ),
    );
  }

  Future<void> removeEntry(String homeId, String entryId) async {
    final c = state[homeId];
    if (c == null) return;
    await setContract(
      homeId,
      c.copyWith(
        entries: [
          for (final e in c.entries)
            if (e.id != entryId) e,
        ],
      ),
    );
  }

  Future<void> markPaid(String homeId, int months, {DateTime? now}) async {
    final c = state[homeId] ?? const HomeContract();
    final paid = extendPaid(c.paidUntil, months, now ?? clock.now());
    await setContract(homeId, c.copyWith(paidUntil: () => paid));
  }
}

final serviceBookProvider =
    NotifierProvider<ServiceBook, Map<String, HomeContract>>(ServiceBook.new);
