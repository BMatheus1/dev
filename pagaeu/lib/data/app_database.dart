import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

class Clients extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 2, max: 80)();
  TextColumn get phone => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Debts extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get clientId => integer().references(Clients, #id)();

  // valor do fiado (em centavos pra evitar erro de float)
  IntColumn get amountCents => integer()();

  // data em que o débito foi feito
  DateTimeColumn get debtDate => dateTime()();

  // data combinada para pagar (vencimento)
  DateTimeColumn get dueDate => dateTime().nullable()();

  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Payments extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Pagamento é geral do CLIENTE (modelo caderneta)
  /// Ex.: Cliente pagou 30 reais hoje
  IntColumn get clientId => integer().references(Clients, #id)();

  /// Valor pago em centavos (ex.: R$ 30,00 = 3000)
  IntColumn get amountCents => integer()();

  /// Data do pagamento (padrão: agora)
  DateTimeColumn get paidAt => dateTime().withDefault(currentDateAndTime)();

  /// Observação opcional (pix, dinheiro, etc)
  TextColumn get note => text().nullable()();
}

/// Métricas do painel inicial (Dashboard)
/// Métricas do painel inicial (Dashboard)
class DashboardMetrics {
  final int totalOpenCents;
  final int owingCount;
  final int paidCount;
  final int receivedThisMonthCents;

  const DashboardMetrics({
    required this.totalOpenCents,
    required this.owingCount,
    required this.paidCount,
    required this.receivedThisMonthCents,
  });
}

/// Cliente + saldo calculado (pra lista do Home)
class ClientBalance {
  final int id;
  final String name;
  final String? phone;
  final int openCents;

  const ClientBalance({
    required this.id,
    required this.name,
    required this.phone,
    required this.openCents,
  });
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'pagaeu.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

@DriftDatabase(tables: [Clients, Debts, Payments])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 2;

  // CLIENTES
  Future<int> addClient({required String name, String? phone}) {
    return into(clients).insert(
      ClientsCompanion.insert(
        name: name.trim(),
        phone: Value(phone?.trim().isEmpty == true ? null : phone?.trim()),
      ),
    );
  }

  Stream<List<Client>> watchClients() => select(clients).watch();

  // DÉBITOS
  Future<int> addDebt({
    required int clientId,
    required int amountCents,
    required DateTime debtDate,
    DateTime? dueDate,
    String? note,
  }) {
    return into(debts).insert(
      DebtsCompanion.insert(
        clientId: clientId,
        amountCents: amountCents,
        debtDate: debtDate,
        dueDate: Value(dueDate),
        note: Value(note?.trim().isEmpty == true ? null : note?.trim()),
      ),
    );
  }

  /// Saldo em aberto do cliente em tempo real.
  /// Fórmula: soma(débitos do cliente) - soma(pagamentos do cliente)
  ///
  /// IMPORTANTE:
  /// Não usamos JOIN com debts + payments porque isso cria multiplicação de linhas
  /// (N débitos x M pagamentos), causando saldo errado e até negativo.
  /// Aqui usamos subqueries independentes (correto e estável).
  Stream<int> watchOpenCentsForClient(int clientId) {
    return customSelect(
      '''
      SELECT
        COALESCE((SELECT SUM(d.amount_cents) FROM debts d WHERE d.client_id = ?1), 0)
        -
        COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.client_id = ?1), 0)
        AS open_cents
      ''',
      variables: [Variable<int>(clientId)],
      readsFrom: {debts, payments}, // avisa o Drift o que observar
    ).watchSingle().map((row) {
      return (row.data['open_cents'] as int?) ?? 0;
    });
  }

  /// Saldo em aberto do cliente UMA VEZ (sem stream).
  Future<int> getOpenCentsForClient(int clientId) async {
    final row = await customSelect(
      '''
      SELECT
        COALESCE((SELECT SUM(d.amount_cents) FROM debts d WHERE d.client_id = ?1), 0)
        -
        COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.client_id = ?1), 0)
        AS open_cents
      ''',
      variables: [Variable<int>(clientId)],
      readsFrom: {debts, payments},
    ).getSingle();

    return (row.data['open_cents'] as int?) ?? 0;
  }

  /// Registra pagamento do cliente sem deixar saldo negativo.
  /// Se tentar pagar mais do que deve, grava apenas o valor do saldo atual.
  Future<int> addPaymentForClientSafe({
    required int clientId,
    required int amountCents,
    DateTime? paidAt,
    String? note,
  }) async {
    if (amountCents <= 0) return 0;

    return transaction(() async {
      final open = await getOpenCentsForClient(clientId);

      if (open <= 0) return 0; // não deve nada

      final applied = amountCents > open ? open : amountCents;

      await into(payments).insert(
        PaymentsCompanion.insert(
          clientId: clientId,
          amountCents: applied,
          paidAt: Value(paidAt ?? DateTime.now()),
          note: Value(note?.trim().isEmpty == true ? null : note?.trim()),
        ),
      );

      return applied;
    });
  }

  /// Registra pagamento do cliente sem deixar saldo negativo.
  /// Se tentar pagar mais do que deve, grava apenas o valor do saldo.

  // SALDO POR CLIENTE: (total de débitos) - (total de pagamentos)
  // O método foi movido para a extensão AppDatabaseClientBalanceExtension abaixo.
  // LISTAR DÉBITOS DE UM CLIENTE
  Stream<List<Debt>> watchDebtsForClient(int clientId) {
    return (select(debts)
          ..where((d) => d.clientId.equals(clientId))
          ..orderBy([(d) => OrderingTerm.desc(d.debtDate)]))
        .watch();
  }

  Stream<List<ClientBalance>> watchClientsWithBalance(int filter) {
    return watchClients().asyncMap((clients) async {
      final result = <ClientBalance>[];

      for (final client in clients) {
        final openCents = await watchOpenCentsForClient(client.id).first;

        result.add(
          ClientBalance(
            id: client.id,
            name: client.name,
            phone: client.phone,
            openCents: openCents,
          ),
        );
      }

      // 0 = todos
      // 1 = devedores
      // 2 = quitados
      if (filter == 1) {
        return result.where((c) => c.openCents > 0).toList();
      } else if (filter == 2) {
        return result.where((c) => c.openCents == 0).toList();
      } else {
        return result;
      }
    });
  }

  /// Registra um pagamento geral do cliente (modelo caderneta).
  /// Isso NÃO está ligado a um débito específico.
  Future<int> addPaymentForClient({
    required int clientId,
    required int amountCents,
    DateTime? paidAt,
    String? note,
  }) {
    return into(payments).insert(
      PaymentsCompanion.insert(
        clientId: clientId,
        amountCents: amountCents,
        paidAt: Value(paidAt ?? DateTime.now()),
        note: Value(note?.trim().isEmpty == true ? null : note?.trim()),
      ),
    );
  }

  /// Retorna um stream com os pagamentos de um cliente.
  Stream<List<Payment>> watchPaymentsForClient(int id) {
    return (select(payments)
          ..where((p) => p.clientId.equals(id))
          ..orderBy([(p) => OrderingTerm.desc(p.paidAt)]))
        .watch();
  }

  /// Observa métricas do Dashboard em tempo real.
  ///
  /// Importante: usamos subqueries (sem JOIN debts+payments juntos)
  /// para evitar multiplicação de linhas (bug clássico).
  Stream<DashboardMetrics> watchDashboardMetrics() {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final nextMonthStart = DateTime(now.year, now.month + 1, 1);

    return customSelect(
      '''
      WITH client_balances AS (
        SELECT
          c.id AS client_id,
          COALESCE((SELECT SUM(d.amount_cents) FROM debts d WHERE d.client_id = c.id), 0)
          -
          COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.client_id = c.id), 0)
          AS open_cents
        FROM clients c
      )
      SELECT
        COALESCE((SELECT SUM(open_cents) FROM client_balances WHERE open_cents > 0), 0) AS total_open_cents,
        COALESCE((SELECT COUNT(*) FROM client_balances WHERE open_cents > 0), 0) AS owing_count,
        COALESCE((SELECT COUNT(*) FROM client_balances WHERE open_cents <= 0), 0) AS paid_count,
        COALESCE((
          SELECT SUM(p.amount_cents)
          FROM payments p
          WHERE p.paid_at >= ?1 AND p.paid_at < ?2
        ), 0) AS received_month_cents
      ''',
      variables: [
        Variable<DateTime>(monthStart),
        Variable<DateTime>(nextMonthStart),
      ],
      readsFrom: {clients, debts, payments},
    ).watchSingle().map((row) {
      final d = row.data;
      return DashboardMetrics(
        totalOpenCents: (d['total_open_cents'] as int?) ?? 0,
        owingCount: (d['owing_count'] as int?) ?? 0,
        paidCount: (d['paid_count'] as int?) ?? 0,
        receivedThisMonthCents: (d['received_month_cents'] as int?) ?? 0,
      );
    });
  }

  // (Removed duplicate ClientBalance class definition)
}
