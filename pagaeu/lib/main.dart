import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data/app_database.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  Intl.defaultLocale = 'pt_BR';
  runApp(PagaeuApp(db: AppDatabase()));
}

class PagaeuApp extends StatelessWidget {
  final AppDatabase db;
  const PagaeuApp({super.key, required this.db});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pagaeu',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
      ),
      home: ClientsPage(db: db),

      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

class ClientsPage extends StatelessWidget {
  final AppDatabase db;
  const ClientsPage({super.key, required this.db});

  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Clientes')),
      body: StreamBuilder<List<ClientBalance>>(
        stream: db.watchClientBalances(),
        builder: (context, snap) {
          final items = snap.data ?? const <ClientBalance>[];
          if (items.isEmpty) {
            return const Center(
              child: Text(
                'Nenhum cliente ainda.\nToque em + para adicionar.',
                textAlign: TextAlign.center,
              ),
            );
          }

          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final it = items[i];
              return ListTile(
                title: Text(it.client.name),
                subtitle: Text(it.client.phone ?? '—'),
                trailing: Text(_money(it.openCents)),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ClientDetailPage(db: db, client: it.client),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => AddClientPage(db: db)));
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

class AddClientPage extends StatefulWidget {
  final AppDatabase db;
  const AddClientPage({super.key, required this.db});

  @override
  State<AddClientPage> createState() => _AddClientPageState();
}

class _AddClientPageState extends State<AddClientPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.db.addClient(name: _nameCtrl.text, phone: _phoneCtrl.text);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Novo cliente')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Informe o nome' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Telefone (opcional)',
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: const Text('Salvar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ClientDetailPage extends StatelessWidget {
  final AppDatabase db;
  final Client client;
  const ClientDetailPage({super.key, required this.db, required this.client});

  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(client.name)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: StreamBuilder<int>(
              stream: db.watchOpenCentsForClient(client.id),
              builder: (context, snap) {
                final open = snap.data ?? 0;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Saldo em aberto',
                            style: TextStyle(fontSize: 16),
                          ),
                        ),
                        Text(
                          _money(open),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Debt>>(
              stream: db.watchDebtsForClient(client.id),
              builder: (context, snap) {
                final debts = snap.data ?? const <Debt>[];
                if (debts.isEmpty) {
                  return const Center(
                    child: Text(
                      'Nenhum débito ainda.\nToque em "Novo débito".',
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: debts.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final d = debts[i];
                    final due = d.dueDate == null ? '—' : _date(d.dueDate!);

                    return ListTile(
                      title: Text(_money(d.amountCents)),
                      subtitle: Text(
                        'Débito: ${_date(d.debtDate)}  •  Pagar: $due'
                        '${d.note == null ? '' : '\n${d.note}'}',
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.extended(
            heroTag: 'newDebt',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AddDebtPage(db: db, client: client),
                ),
              );
            },
            icon: const Icon(Icons.add),
            label: const Text('Novo débito'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'receive',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ReceivePaymentPage(db: db, client: client),
                ),
              );
            },
            icon: const Icon(Icons.payments),
            label: const Text('Receber'),
          ),
        ],
      ),
    );
  }
}

class ReceivePaymentPage extends StatefulWidget {
  final AppDatabase db;
  final Client client;
  const ReceivePaymentPage({super.key, required this.db, required this.client});

  @override
  State<ReceivePaymentPage> createState() => _ReceivePaymentPageState();
}

class _ReceivePaymentPageState extends State<ReceivePaymentPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receber pagamento')),
      body: const Center(child: Text('Receber pagamento page')),
    );
  }
}

class AddDebtPage extends StatefulWidget {
  final AppDatabase db;
  final Client client;
  const AddDebtPage({super.key, required this.db, required this.client});

  @override
  State<AddDebtPage> createState() => _AddDebtPageState();
}

class _AddDebtPageState extends State<AddDebtPage> {
  final _formKey = GlobalKey<FormState>();
  final _valueCtrl = TextEditingController();
  DateTime _debtDate = DateTime.now();
  DateTime? _dueDate;
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _valueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  int _parseCents(String raw) {
    // aceita: 10, 10.5, 10,50
    final cleaned = raw.trim().replaceAll('.', '').replaceAll(',', '.');
    final v = double.tryParse(cleaned) ?? 0;
    return (v * 100).round();
  }

  Future<void> _pickDebtDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: _debtDate,
    );
    if (picked != null) setState(() => _debtDate = picked);
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: _dueDate ?? _debtDate,
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final cents = _parseCents(_valueCtrl.text);
    await widget.db.addDebt(
      clientId: widget.client.id,
      amountCents: cents,
      debtDate: _debtDate,
      dueDate: _dueDate,
      note: _noteCtrl.text,
    );

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Novo débito')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text('Cliente: ${widget.client.name}'),
              const SizedBox(height: 12),
              TextFormField(
                controller: _valueCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Valor (R\$)',
                  hintText: 'Ex: 12,50',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Informe o valor';
                  if (_parseCents(v) <= 0) return 'Valor inválido';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Data do débito'),
                subtitle: Text(
                  '${_debtDate.day}/${_debtDate.month}/${_debtDate.year}',
                ),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickDebtDate,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Vencimento (dia de pagar)'),
                subtitle: Text(
                  _dueDate == null
                      ? 'Não definido'
                      : '${_dueDate!.day}/${_dueDate!.month}/${_dueDate!.year}',
                ),
                trailing: const Icon(Icons.event),
                onTap: _pickDueDate,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  hintText: 'Ex: 3 cervejas + 1 porção',
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: const Text('Salvar débito'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
