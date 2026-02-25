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

  // em vez de debtId
  IntColumn get clientId => integer().references(Clients, #id)();

  IntColumn get amountCents => integer()();
  DateTimeColumn get paidAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get note => text().nullable()(); // opcional: "pagou no pix"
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

  Stream<int> watchOpenCentsForClient(int clientId) {
    final debtSum = debts.amountCents.sum();
    final paySum = payments.amountCents.sum();

    final q =
        selectOnly(clients).join([
            leftOuterJoin(debts, debts.clientId.equalsExp(clients.id)),
            leftOuterJoin(payments, payments.clientId.equalsExp(clients.id)),
          ])
          ..addColumns([debtSum, paySum])
          ..where(clients.id.equals(clientId));

    return q.watchSingle().map((row) {
      final d = row.read(debtSum) ?? 0;
      final p = row.read(paySum) ?? 0;
      return d - p;
    });
  }

  // SALDO POR CLIENTE: (total de débitos) - (total de pagamentos)
  Stream<List<ClientBalance>> watchClientBalances() {
    final totalDebts = debts.amountCents.sum();
    final q =
        select(
            clients,
          ).join([leftOuterJoin(debts, debts.clientId.equalsExp(clients.id))])
          ..addColumns([totalDebts])
          ..groupBy([clients.id]);

    return q.watch().map((rows) {
      return rows.map((r) {
        final c = r.readTable(clients);
        final debtSum = r.read(totalDebts) ?? 0;
        return ClientBalance(client: c, openCents: debtSum);
      }).toList();
    });
  }

  // LISTAR DÉBITOS DE UM CLIENTE
  Stream<List<Debt>> watchDebtsForClient(int clientId) {
    return (select(debts)
          ..where((d) => d.clientId.equals(clientId))
          ..orderBy([(d) => OrderingTerm.desc(d.debtDate)]))
        .watch();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'pagaeu.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

class ClientBalance {
  final Client client;
  final int openCents;
  ClientBalance({required this.client, required this.openCents});
}
