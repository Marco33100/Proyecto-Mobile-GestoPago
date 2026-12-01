import 'package:flutter/material.dart';
import '../services/admin_api_service.dart';
import '../services/payment_api_service.dart';
import '../theme.dart';
import '../utils/money_format.dart';
import '../widgets/management_layout.dart';
import '../widgets/responsive.dart';
import '../widgets/surfaces.dart';

class BankAccountsPage extends StatefulWidget {
  const BankAccountsPage({super.key, required this.api});
  final AdminApiService api;
  @override
  State<BankAccountsPage> createState() => _BankAccountsPageState();
}

class _BankAccountsPageState extends State<BankAccountsPage> {
  final _number = TextEditingController();
  final _form = GlobalKey<FormState>();
  AdminPageResult? _page;
  Map<String, dynamic>? _account;
  Map<String, dynamic>? _balance;
  final _accountKey = GlobalKey();
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is PaymentFailure
              ? e.message
              : 'No se pudo consultar la cuenta.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load(int index) => _run(() async {
    final page = await widget.api.search('cuentas', {}, index);
    if (mounted) setState(() => _page = page);
  });

  Future<void> _lookup([String? number]) async {
    if (_busy) return;
    if (number == null && !_form.currentState!.validate()) return;
    final selected = (number ?? _number.text).trim().toUpperCase();
    _number.text = selected;
    setState(() {
      _account = null;
      _balance = null;
    });
    await _run(() async {
      final account = await widget.api.account(selected);
      if (mounted) setState(() => _account = account);
      final balance = await widget.api.balance(selected);
      if (!mounted) return;
      setState(() => _balance = balance);
      // Elegida desde el listado, la cuenta queda arriba y fuera de la vista.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _accountKey.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(
            target,
            alignment: 0.1,
            duration: AppMotion.of(target, AppMotion.page),
            curve: AppMotion.curve,
          );
        }
      });
    });
  }

  Future<void> _refreshBalance() async {
    if (_busy) return;
    setState(() => _balance = null);
    await _run(() async {
      final balance = await widget.api.balance(
        _account!['numeroCuenta'] as String,
      );
      if (mounted) setState(() => _balance = balance);
    });
  }

  @override
  Widget build(BuildContext context) => ManagementLayout(
    title: 'Cuentas bancarias',
    busy: _busy,
    error: _error,
    maxWidth: ContentWidth.wide,
    pagination: _page?.paged != true
        ? null
        : PaginationBar(
            page: _page!.page,
            isLast: _page!.last,
            busy: _busy,
            onPage: _load,
          ),
    children: [
      const Text(
        'Consulta una cuenta por su número o selecciona una cuenta activa del listado.',
      ),
      const SizedBox(height: AppSpace.lg),
      ManagementCard(
        children: [
          Form(
            key: _form,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final field = TextFormField(
                  key: const ValueKey('account-number'),
                  controller: _number,
                  enabled: !_busy,
                  maxLength: 24,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Número de cuenta',
                    hintText: 'CTA-…',
                    counterText: '',
                  ),
                  onFieldSubmitted: (_) => _lookup(),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) =>
                      RegExp(
                        r'^CTA-[0-9A-F]{20}$',
                        caseSensitive: false,
                      ).hasMatch(v?.trim() ?? '')
                      ? null
                      : 'Escribe CTA- y los 20 caracteres de la cuenta',
                );
                final button = FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(60),
                  ),
                  onPressed: _busy ? null : () => _lookup(),
                  icon: const Icon(Icons.search),
                  label: const Text('Consultar cuenta'),
                );
                if (constraints.maxWidth < Breakpoints.medium) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      field,
                      const SizedBox(height: AppSpace.md),
                      button,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: AppSpace.lg),
                    SizedBox(width: 220, child: button),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      if (_account case final account?) ...[
        InkPanel(
          key: _accountKey,
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // En teléfono el estado baja: el número no debe partirse.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: AppSpace.md,
                runSpacing: AppSpace.md,
                children: [
                  LabeledValue(
                    'Cuenta consultada',
                    '${account['numeroCuenta']}',
                    onInk: true,
                  ),
                  StatusPill(
                    active: account['activa'] == true,
                    label: account['activa'] == true ? 'Activa' : 'Inactiva',
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              if (_balance case final balance?)
                Wrap(
                  spacing: AppSpace.xxxl,
                  runSpacing: AppSpace.lg,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    LabeledValue(
                      'Disponible',
                      MoneyFormat.mxn(balance['saldoDisponible']),
                      style: Theme.of(context).textTheme.headlineMedium,
                      onInk: true,
                    ),
                    LabeledValue(
                      'Saldo',
                      MoneyFormat.mxn(balance['saldo']),
                      onInk: true,
                    ),
                    LabeledValue(
                      'Retenido',
                      MoneyFormat.mxn(balance['saldoRetenido']),
                      onInk: true,
                    ),
                  ],
                )
              else
                Text(
                  _busy
                      ? 'Consultando el saldo…'
                      : 'No se pudo actualizar el saldo. Vuelve a consultarlo.',
                  style: const TextStyle(color: onInkMuted),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: warmSurface),
                  onPressed: _busy ? null : _refreshBalance,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Actualizar saldo'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xl),
      ],
      Row(
        children: [
          Expanded(
            child: Text(
              'Cuentas activas',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: 'Actualizar cuentas',
            onPressed: _busy ? null : () => _load(_page?.page ?? 0),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      if (_page case final page?) ...[
        Text('${page.total} cuentas · Página ${page.page + 1}'),
        const SizedBox(height: 14),
        if (page.items.isEmpty)
          const Text('No se encontraron cuentas activas.'),
        ResponsiveGrid(
          minItemWidth: 300,
          children: [
            for (final item in page.items)
              ManagementCard(
                children: [
                  SelectableText(
                    '${item['numeroCuenta']}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: mutedInk),
                  ),
                  const SizedBox(height: AppSpace.md),
                  LabeledValue(
                    'Disponible',
                    MoneyFormat.mxn(item['saldoDisponible']),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _lookup(item['numeroCuenta'] as String),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: const Text('Ver cuenta y saldo'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    ],
  );
}
