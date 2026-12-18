import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:synchronized/synchronized.dart';

import '../data/queries.dart';
import '../data/repository.dart';
import '../domain/ledger.dart';
import '../services/notifications.dart';

class Session {
  final LedgerRepository repository;
  final LedgerView initial;
  final Alerts alerts;
  bool enabled;
  Session(this.repository, this.initial, this.alerts, this.enabled);
  static Future<Session> start(
    LedgerRepository repository,
    Alerts alerts,
  ) async {
    final events = <RowData>[];
    final view = await repository.refresh(
      now: DateTime.now(),
      outgoing: events,
    );
    return Session(repository, view, alerts, await alerts.sync(view, events));
  }
}

final sessionProvider = Provider<Session>(
  (ref) => throw StateError('Missing session'),
);
final ledgerProvider = NotifierProvider<Ledger, LedgerView>(Ledger.new);

class Ledger extends Notifier<LedgerView> {
  final _lock = Lock();
  @override
  LedgerView build() => ref.read(sessionProvider).initial;
  Future<void> change([
    Future<void> Function(Writer)? write,
    bool clear = false,
  ]) => _lock.synchronized(() async {
    final session = ref.read(sessionProvider);
    final outgoing = <RowData>[];
    final view = await session.repository.refresh(
      change: write,
      now: DateTime.now(),
      outgoing: outgoing,
    );
    session.enabled = await session.alerts.sync(view, outgoing, clear: clear);
    if (ref.mounted) state = view;
  });
}

Queries _queries(Ref ref) {
  ref.watch(ledgerProvider);
  return ref.read(sessionProvider).repository.queries;
}

final totalsProvider = FutureProvider.autoDispose.family<Totals, Filter>(
  (ref, f) => _queries(ref).totals(f),
);
typedef PageKey = ({Filter f, int offset, int count});
final pageProvider = FutureProvider.autoDispose.family<List<RowData>, PageKey>(
  (ref, key) =>
      _queries(ref).history(key.f, offset: key.offset, limit: key.count),
);
final recordProvider = FutureProvider.autoDispose
    .family<RowData?, (String, String)>(
      (ref, key) => _queries(ref).byId(key.$1, key.$2),
    );
