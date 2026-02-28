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
      home: HomePage(db: db),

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

class HomePage extends StatefulWidget {
  final AppDatabase db;
  const HomePage({super.key, required this.db});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _filter = 0; // 0 todos, 1 devendo, 2 em dia

  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll(".", ",")}';

  @override
  Widget build(BuildContext context) {
    final db = widget.db;

    return Scaffold(
      appBar: AppBar(title: const Text('Pagaeu')),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => AddClientPage(db: db)));
        },
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // ======= DASHBOARD (cards) =======
          Padding(
            padding: const EdgeInsets.all(16),
            child: StreamBuilder<DashboardMetrics>(
              stream: db.watchDashboardMetrics(),
              builder: (context, snap) {
                final m = snap.data;
                if (m == null) {
                  return const SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            title: 'Total a receber',
                            value: _money(m.totalOpenCents),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _MetricCard(
                            title: 'Recebido no mês',
                            value: _money(m.receivedThisMonthCents),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            title: 'Clientes devendo',
                            value: '${m.owingCount}',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _MetricCard(
                            title: 'Clientes em dia',
                            value: '${m.paidCount}',
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),

          // ======= FILTRO (chips) =======
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Todos'),
                  selected: _filter == 0,
                  onSelected: (_) => setState(() => _filter = 0),
                ),
                ChoiceChip(
                  label: const Text('Devendo'),
                  selected: _filter == 1,
                  onSelected: (_) => setState(() => _filter = 1),
                ),
                ChoiceChip(
                  label: const Text('Em dia'),
                  selected: _filter == 2,
                  onSelected: (_) => setState(() => _filter = 2),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // ======= LISTA DE CLIENTES COM SALDO =======
          Expanded(
            child: StreamBuilder<List<ClientBalance>>(
              stream: db.watchClientsWithBalance(_filter),
              builder: (context, snap) {
                final items = snap.data ?? const <ClientBalance>[];

                if (items.isEmpty) {
                  return const Center(
                    child: Text('Nenhum cliente encontrado.'),
                  );
                }

                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final it = items[i];

                    // Criamos um Client básico só para abrir o detalhe

                    return ListTile(
                      title: Text(it.name),
                      subtitle: Text(it.phone ?? '-'),
                      trailing: Text(_money(it.openCents)),
                      onTap: () {
                        final client = Client(
                          id: it.id,
                          name: it.name,
                          phone: it.phone,
                          createdAt: DateTime.now(),
                        );

                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ClientDetailPage(db: db, client: client),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Card simples de métrica (reutilizável e fácil de manter)
class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  const _MetricCard({required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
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
        stream: db.watchClientsWithBalance(0),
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
                title: Text(it.name),
                subtitle: Text(it.phone ?? '—'),
                trailing: Text(_money(it.openCents)),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ClientDetailPage(
                        db: db,
                        client: Client(
                          id: it.id,
                          name: it.name,
                          phone: it.phone,
                          createdAt: DateTime.now(),
                        ),
                      ),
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

class ClientDetailPage extends StatefulWidget {
  final AppDatabase db;
  final Client client;
  const ClientDetailPage({super.key, required this.db, required this.client});

  @override
  State<ClientDetailPage> createState() => _ClientDetailPageState();
}

class _ClientDetailPageState extends State<ClientDetailPage> {
  // Atalhos para não ficar repetindo widget.db / widget.client
  AppDatabase get db => widget.db;
  Client get client => widget.client;

  /// Formata dinheiro a partir de centavos (ex: 3000 -> "R$ 30,00")
  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}';

  /// Formata data (dd/mm/aaaa)
  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(client.name)),

      // Corpo: Saldo + Débitos + Pagamentos
      body: Column(
        children: [
          // =========================
          // 1) SALDO (débitos - pagamentos)
          // =========================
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

          // =========================
          // 2) LISTA DE DÉBITOS (o que foi comprado / quando / vencimento)
          // =========================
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

                return ListView(
                  children: [
                    // Título Débitos
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: Text(
                        'Débitos',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),

                    ...debts.map((d) {
                      final due = d.dueDate == null ? '—' : _date(d.dueDate!);
                      return ListTile(
                        title: Text(_money(d.amountCents)),
                        subtitle: Text(
                          'Débito: ${_date(d.debtDate)}  •  Pagar: $due'
                          '${d.note == null ? '' : '\n${d.note}'}',
                        ),
                      );
                    }),

                    const Divider(),

                    // =========================
                    // 3) HISTÓRICO DE PAGAMENTOS (valores pagos registrados)
                    // =========================
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: Text(
                        'Pagamentos',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),

                    StreamBuilder<List<Payment>>(
                      stream: db.watchPaymentsForClient(client.id),
                      builder: (context, paySnap) {
                        final pays = paySnap.data ?? const <Payment>[];

                        if (pays.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Text('Nenhum pagamento registrado ainda.'),
                          );
                        }

                        return Column(
                          children: pays.map((p) {
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.payments),
                              title: Text(_money(p.amountCents)),
                              subtitle: Text(
                                '${_date(p.paidAt)}'
                                '${p.note == null ? '' : ' • ${p.note}'}',
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),

                    const SizedBox(height: 80), // espaço pros botões não cobrir
                  ],
                );
              },
            ),
          ),
        ],
      ),

      // =========================
      // Botões: Novo débito + Receber
      // =========================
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
  // Form para validar campos
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _valueCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  // Data do pagamento
  DateTime _paidAt = DateTime.now();

  // Para bloquear botão enquanto salva
  bool _saving = false;

  @override
  void dispose() {
    _valueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  /// Converte texto "30,00" ou "30.00" em centavos (3000)
  int _parseCents(String raw) {
    final cleaned = raw.trim().replaceAll('.', '').replaceAll(',', '.');
    final v = double.tryParse(cleaned) ?? 0;
    return (v * 100).round();
  }

  Future<void> _pickPaidAt() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: _paidAt,
    );
    if (picked != null) setState(() => _paidAt = picked);
  }

  /// ✅ AQUI é o principal: salva pagamento e abate saldo
  Future<void> _confirm() async {
    if (!_formKey.currentState!.validate()) return;

    final cents = _parseCents(_valueCtrl.text);

    setState(() => _saving = true);
    try {
      // Importante: usar o SAFE para não deixar negativo
      final applied = await widget.db.addPaymentForClientSafe(
        clientId: widget.client.id,
        amountCents: cents,
        paidAt: _paidAt,
        note: _noteCtrl.text,
      );

      if (!mounted) return;

      if (applied == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nada para abater. O cliente não deve.'),
          ),
        );
        return;
      }

      // Volta para a tela do cliente: o saldo atualiza via Stream
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao salvar: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _money(int cents) =>
      'R\$ ${(cents / 100).toStringAsFixed(2).replaceAll(".", ",")}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receber pagamento')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cliente: ${widget.client.name}'),
              const SizedBox(height: 8),

              // ✅ Mostra saldo atual AO VIVO (para o usuário saber)
              FutureBuilder<int>(
                future: widget.db.getOpenCentsForClient(widget.client.id),
                builder: (context, snap) {
                  final open = snap.data ?? 0;
                  return Text(
                    'Saldo atual: ${_money(open)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  );
                },
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller: _valueCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Valor recebido (R\$)',
                  hintText: 'Ex: 30,00',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Informe o valor';
                  final c = _parseCents(v);
                  if (c <= 0) return 'Valor inválido';
                  return null;
                },
              ),

              const SizedBox(height: 12),

              // Botão para preencher com o saldo (evita erro e evita negativo)
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    final open = await widget.db.getOpenCentsForClient(
                      widget.client.id,
                    );
                    if (open > 0) {
                      _valueCtrl.text = (open / 100)
                          .toStringAsFixed(2)
                          .replaceAll('.', ',');
                    } else {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Cliente não tem saldo.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.done_all),
                  label: const Text('Receber tudo'),
                ),
              ),

              const SizedBox(height: 12),

              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Data do pagamento'),
                subtitle: Text(
                  '${_paidAt.day}/${_paidAt.month}/${_paidAt.year}',
                ),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickPaidAt,
              ),

              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  hintText: 'Pix / Dinheiro / Troco',
                ),
              ),

              const Spacer(),

              // ✅ O botão Confirmar tem que chamar _confirm
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _confirm,
                  icon: const Icon(Icons.check),
                  label: Text(_saving ? 'Salvando...' : 'Confirmar'),
                ),
              ),
            ],
          ),
        ),
      ),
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
