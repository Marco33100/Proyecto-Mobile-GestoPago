import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/catalog.dart';
import '../services/admin_api_service.dart';
import '../services/auth_api_service.dart';
import '../services/payment_api_service.dart';
import '../theme.dart';
import '../utils/money_format.dart';
import '../utils/date_only.dart';
import '../utils/display_format.dart';
import '../validation/input_filters.dart';
import '../widgets/surfaces.dart';
import '../widgets/app_dialog.dart';
import '../widgets/management_layout.dart';
import '../widgets/profile_header.dart';
import '../widgets/responsive.dart';
import 'register_page.dart';

class AdminSearchPage extends StatefulWidget {
  const AdminSearchPage({
    super.key,
    required this.section,
    required this.api,
    required this.authApi,
  });
  final String section;
  final AdminApiService api;
  final AuthApiService authApi;
  @override
  State<AdminSearchPage> createState() => _AdminSearchPageState();
}

class _AdminSearchPageState extends State<AdminSearchPage> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  Map<String, dynamic> _filters = {};
  AdminPageResult? _result;
  bool? _active;
  bool _busy = false;
  bool _moreFilters = false;
  String? _error;
  bool get _clients => widget.section == 'clientes';

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load(int page) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.search(widget.section, _filters, page);
      if (mounted) setState(() => _result = result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is PaymentFailure
              ? e.message
              : 'No se pudo cargar la información.';
          _result = null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Filtros avanzados con valor: se cuentan en "Más filtros".
  int get _advancedInUse => const [
    'correo',
    'numeroCuenta',
    'id',
    'desde',
    'hasta',
  ].where((key) => (_fields[key]?.text.trim() ?? '').isNotEmpty).length;

  void _clear() {
    for (final controller in _fields.values) {
      controller.clear();
    }
    setState(() => _active = null);
    _filters = {};
    _load(0);
  }

  void _search() {
    if (!_form.currentState!.validate()) return;
    _filters = {
      for (final entry in _fields.entries)
        if (entry.value.text.trim().isNotEmpty)
          entry.key: entry.key == 'id'
              ? int.parse(entry.value.text.trim())
              : entry.value.text.trim(),
      if (_active != null) 'activo': _active,
    };
    _load(0);
  }

  Widget _field(String key, String label, {int max = 100}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      key: ValueKey('filter-$key'),
      controller: _fields.putIfAbsent(key, TextEditingController.new),
      enabled: !_busy,
      decoration: InputDecoration(labelText: label),
      inputFormatters: [
        LengthLimitingTextInputFormatter(max),
        ...switch (key) {
          'id' || 'telefono' => [FilteringTextInputFormatter.digitsOnly],
          'desde' ||
          'hasta' => [FilteringTextInputFormatter.allow(RegExp(r'[0-9-]'))],
          _ => InputFilters.forField(key),
        },
      ],
      keyboardType: key == 'id' || key == 'telefono'
          ? TextInputType.number
          : TextInputType.text,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return null;
        if (key == 'desde' || key == 'hasta') {
          final date = DateOnly.tryParse(text);
          if (date == null) return 'Usa una fecha válida: AAAA-MM-DD';
          final from = DateOnly.tryParse(_fields['desde']?.text.trim() ?? '');
          if (key == 'hasta' && from != null && date.isBefore(from)) {
            return 'La fecha final no puede ser anterior a la inicial';
          }
        }
        if (key == 'id' &&
            (int.tryParse(text) == null || int.parse(text) <= 0)) {
          return 'Escribe un identificador positivo';
        }
        if (key == 'correo' &&
            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
          return 'Escribe un correo válido';
        }
        if (key == 'telefono' && !RegExp(r'^\d{10}$').hasMatch(text)) {
          return 'Escribe diez dígitos';
        }
        return null;
      },
    ),
  );

  Future<void> _detail(Map<String, dynamic> client) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ClientDetailPage(
          client: client,
          api: widget.api,
          authApi: widget.authApi,
        ),
      ),
    );
    if (changed == true && mounted) await _load(_result?.page ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final primary = _clients
        ? [
            _field('nombre', 'Nombre', max: 50),
            _field('rfc', 'RFC', max: 13),
            _field('curp', 'CURP', max: 18),
          ]
        : [
            _field('nombre', 'Nombre', max: 203),
            _field('correo', 'Correo exacto', max: 254),
            _field('telefono', 'Teléfono móvil', max: 10),
          ];
    final inUse = _advancedInUse;
    return ManagementLayout(
      title: _clients ? 'Clientes' : 'Usuarios',
      busy: _busy,
      error: _error,
      maxWidth: ContentWidth.wide,
      pagination: _result?.paged != true
          ? null
          : PaginationBar(
              page: _result!.page,
              isLast: _result!.last,
              busy: _busy,
              onPage: _load,
            ),
      children: [
        Text(
          _clients
              ? 'Busca por nombre, RFC o CURP; basta con una parte. Para editar o dar de baja, abre el cliente.'
              : 'Accesos para iniciar sesión (clientes y ejecutivos). Para editar datos de una persona usa Clientes.',
        ),
        const SizedBox(height: AppSpace.lg),
        ManagementCard(
          children: [
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResponsiveGrid(
                    minItemWidth: 240,
                    spacing: 16,
                    children: primary,
                  ),
                  if (_clients && _moreFilters) ...[
                    Text(
                      'Valores exactos',
                      style: textTheme.labelLarge?.copyWith(color: mutedInk),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    ResponsiveGrid(
                      minItemWidth: 240,
                      spacing: 16,
                      children: [
                        _field('correo', 'Correo', max: 100),
                        _field('numeroCuenta', 'Número de cuenta', max: 24),
                        _field('id', 'ID de cliente', max: 18),
                        _field('desde', 'Registro desde (AAAA-MM-DD)', max: 10),
                        _field('hasta', 'Registro hasta (AAAA-MM-DD)', max: 10),
                      ],
                    ),
                  ],
                  Wrap(
                    spacing: AppSpace.lg,
                    runSpacing: AppSpace.md,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final (value, label) in const [
                            (null, 'Todos'),
                            (true, 'Activos'),
                            (false, 'Inactivos'),
                          ])
                            ChoiceChip(
                              label: Text(label),
                              selected: _active == value,
                              onSelected: _busy
                                  ? null
                                  : (_) => setState(() => _active = value),
                            ),
                          if (_clients)
                            TextButton.icon(
                              onPressed: () =>
                                  setState(() => _moreFilters = !_moreFilters),
                              icon: Icon(
                                _moreFilters
                                    ? Icons.expand_less_rounded
                                    : Icons.tune_rounded,
                              ),
                              label: Text(
                                _moreFilters
                                    ? 'Menos filtros'
                                    : inUse == 0
                                    ? 'Más filtros'
                                    : 'Más filtros ($inUse)',
                              ),
                            ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _busy ? null : _clear,
                            child: const Text('Limpiar'),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(160, 48),
                            ),
                            onPressed: _busy ? null : _search,
                            icon: const Icon(Icons.search),
                            label: const Text('Buscar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xl),
        if (_result case final result?) ...[
          Text(
            result.total == 1 ? '1 resultado' : '${result.total} resultados',
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpace.md),
          if (result.items.isEmpty) const Text('No se encontraron datos.'),
          ResponsiveGrid(
            children: [for (final item in result.items) _resultCard(item)],
          ),
        ],
        if (_error != null)
          TextButton(
            onPressed: _busy ? null : () => _load(0),
            child: const Text('Reintentar consulta'),
          ),
      ],
    );
  }

  Widget _resultCard(Map<String, dynamic> item) {
    final textTheme = Theme.of(context).textTheme;
    final name = _clients ? clientName(item) : '${item['nombre'] ?? ''}';
    final active = item['activo'] == true;
    final muted = textTheme.bodySmall?.copyWith(color: mutedInk);
    return ManagementCard(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: sage,
              foregroundColor: ink,
              child: Text(
                initialsOf(name),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium,
                  ),
                  Text(
                    '${item['correo'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(color: mutedInk),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            StatusPill(active: active, label: active ? 'Activo' : 'Inactivo'),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        if (_clients) ...[
          Text('RFC  ${item['rfc'] ?? '—'}', style: muted),
          Text('CURP  ${item['curp'] ?? '—'}', style: muted),
        ] else
          Text(
            'Teléfono  ${item['telefono'] ?? 'Sin teléfono asociado'}',
            style: muted,
          ),
        if (_clients)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _detail(item),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('Ver cliente'),
            ),
          ),
      ],
    );
  }
}

String clientName(Map<String, dynamic> client) =>
    ['nombre', 'segundoNombre', 'apellidoPaterno', 'apellidoMaterno']
        .map((key) => client[key]?.toString() ?? '')
        .where((part) => part.isNotEmpty)
        .join(' ');

class ClientDetailPage extends StatefulWidget {
  const ClientDetailPage({
    super.key,
    required this.client,
    required this.api,
    required this.authApi,
  });
  final Map<String, dynamic> client;
  final AdminApiService api;
  final AuthApiService authApi;
  @override
  State<ClientDetailPage> createState() => _ClientDetailPageState();
}

class _ClientDetailPageState extends State<ClientDetailPage> {
  bool _busy = false;
  String? _error;

  /// Solicitud por cuenta y monto: reintentar tras un fallo de red no duplica.
  final _balanceRequests = <String, String>{};

  Future<void> _assignBalance(Map<String, dynamic> accountData) async {
    final account = accountData['numeroCuenta'] as String;
    final amount = await _askAmount(accountData);
    if (amount == null || !mounted) return;
    final money = MoneyFormat.mxn(amount);
    final confirmed = await confirmManagementAction(
      context,
      'Asignar saldo',
      'Esta operación no se puede deshacer.',
      icon: Icons.account_balance_wallet_outlined,
      child: _DialogSummary(
        children: [
          LabeledValue(
            'Se sumarán',
            money,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          LabeledValue('A la cuenta', account),
        ],
      ),
    );
    if (!confirmed || !mounted) return;
    final requestId = _balanceRequests.putIfAbsent(
      '$account|$money',
      PendingPaymentStore.newId,
    );
    await _run(() async {
      await widget.api.assignBalance(requestId, account, amount);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Saldo asignado: $money')));
      }
    });
  }

  Future<String?> _askAmount(Map<String, dynamic> account) {
    final form = GlobalKey<FormState>();
    var amount = '';
    void submit(BuildContext context) {
      if (form.currentState!.validate()) Navigator.pop(context, amount);
    }

    return showDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Asignar saldo',
        confirmLabel: 'Continuar',
        onConfirm: () => submit(context),
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DialogSummary(
                children: [
                  LabeledValue('Cuenta', '${account['numeroCuenta']}'),
                  LabeledValue(
                    'Disponible ahora',
                    MoneyFormat.mxn(account['saldoDisponible']),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              TextFormField(
                key: const ValueKey('assign-amount'),
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: InputFilters.forField('monto'),
                style: Theme.of(context).textTheme.titleLarge,
                decoration: const InputDecoration(
                  labelText: 'Monto a sumar',
                  errorMaxLines: 2,
                  prefixText: '\$ ',
                ),
                onChanged: (value) => amount = value,
                onFieldSubmitted: (_) => submit(context),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (value) =>
                    RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value ?? '') &&
                        RegExp('[1-9]').hasMatch(value!)
                    ? null
                    : 'Escribe un monto mayor que cero, por ejemplo 150.50',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setActive(bool active, {String? account}) async {
    final (title, message) = switch ((active, account == null)) {
      (false, true) => (
        'Desactivar cliente',
        'Se desactivará el cliente y sus cuentas. ¿Deseas continuar?',
      ),
      (false, false) => (
        'Desactivar cuenta',
        'La cuenta dejará de permitir operaciones. No se cambia su saldo.',
      ),
      (true, true) => (
        'Reactivar cliente',
        'El cliente podrá iniciar sesión de nuevo. Sus cuentas siguen inactivas: reactívalas después, una por una.',
      ),
      (true, false) => (
        'Reactivar cuenta',
        'La cuenta volverá a permitir operaciones. No se cambia su saldo.',
      ),
    };
    final confirmed = await confirmManagementAction(
      context,
      title,
      message,
      icon: active
          ? Icons.restart_alt_rounded
          : account == null
          ? Icons.person_off_outlined
          : Icons.block_rounded,
      danger: !active,
    );
    if (!confirmed || !mounted) return;
    await _run(() {
      if (account != null) return widget.api.setAccountActive(account, active);
      final id = widget.client['id'] as int;
      return active
          ? widget.api.reactivateClient(id)
          : widget.api.deactivateClient(id);
    });
  }

  /// Ejecuta el cambio y vuelve al listado, que se recarga.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      // Si la sesión se cerró mientras tanto, ya no hay qué cerrar: se quitaría el login.
      if (mounted && Navigator.canPop(context)) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is PaymentFailure
              ? e.message
              : 'No fue posible completar la operación.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => RegisterPage(
          authApi: widget.authApi,
          session: widget.api.session,
          initialClient: widget.client,
          adminApi: widget.api,
        ),
      ),
    );
    if (result != null && mounted && Navigator.canPop(context)) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    final accounts = (client['cuentas'] as List? ?? [])
        .whereType<Map<String, dynamic>>();
    final accountCards = [
      if (accounts.isEmpty)
        const ManagementCard(children: [Text('Sin cuentas registradas.')]),
      for (final account in accounts) _accountCard(account),
    ];
    // Salir a medio envío perdería la solicitud y repetirla duplicaría el saldo.
    return PopScope(
      canPop: !_busy,
      child: ManagementLayout(
        title: 'Detalle del cliente',
        showHeading: false,
        busy: _busy,
        error: _error,
        maxWidth: ContentWidth.wide,
        children: [
          ProfileHeader(
            name: clientName(client),
            email: '${client['correo'] ?? ''}',
            role: 'Cliente',
            active: client['activo'] as bool?,
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(
            builder: (context, constraints) {
              // En teléfono lo primero es la cuenta: es lo que se viene a operar.
              if (constraints.maxWidth < 720) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...accountCards, _information(), _access()],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _information()),
                  const SizedBox(width: AppSpace.xl),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [...accountCards, _access()],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _information() {
    final client = widget.client;
    final address = client['domicilio'];
    String value(String key) =>
        textOf(client[key]).isEmpty ? 'Sin dato' : textOf(client[key]);
    return ManagementCard(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Información', style: Theme.of(context).textTheme.titleLarge),
            TextButton.icon(
              onPressed: _busy ? null : _edit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar información'),
            ),
          ],
        ),
        _section('Contacto', [
          LabeledValue('Correo', value('correo')),
          LabeledValue('Teléfono móvil', value('telefonoMovil')),
          LabeledValue('Teléfono alternativo', value('telefonoAlternativo')),
        ]),
        _section('Datos personales', [
          LabeledValue('CURP', value('curp')),
          LabeledValue('RFC', value('rfc')),
          LabeledValue(
            'Fecha de nacimiento',
            value('fechaNacimiento').split('-').reversed.join('/'),
          ),
          LabeledValue('Sexo', optionLabel(value('sexo'))),
          LabeledValue('Estado civil', optionLabel(value('estadoCivil'))),
          LabeledValue('Nacionalidad', value('nacionalidad')),
        ]),
        _section('Empleo', [
          LabeledValue('Ocupación', value('ocupacion')),
          LabeledValue('Empresa', value('empresa')),
          LabeledValue(
            'Ingreso mensual',
            MoneyFormat.mxn(client['ingresoMensual']),
          ),
        ]),
        if (address is Map)
          _section('Domicilio', [
            LabeledValue(
              'Calle y número',
              [
                textOf(address['calle']),
                textOf(address['numeroExterior']),
                if (textOf(address['numeroInterior']).isNotEmpty)
                  'Int. ${textOf(address['numeroInterior'])}',
              ].join(' '),
            ),
            LabeledValue('Colonia', textOf(address['colonia'])),
            LabeledValue('Municipio', textOf(address['municipio'])),
            LabeledValue('Estado', textOf(address['estado'])),
            LabeledValue('Código postal', textOf(address['codigoPostal'])),
            LabeledValue('País', textOf(address['pais'])),
          ]),
      ],
    );
  }

  Widget _section(String title, List<Widget> values) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: AppSpace.xl),
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpace.md),
      ResponsiveGrid(
        minItemWidth: 200,
        maxColumns: 2,
        spacing: AppSpace.lg,
        children: [
          for (final value in values)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.md),
              child: value,
            ),
        ],
      ),
    ],
  );

  Widget _accountCard(Map<String, dynamic> account) {
    final active = account['activa'] == true;
    final textTheme = Theme.of(context).textTheme;
    return ManagementCard(
      children: [
        Row(
          children: [
            Expanded(child: Text('Cuenta', style: textTheme.titleLarge)),
            StatusPill(active: active, label: active ? 'Activa' : 'Inactiva'),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        SelectableText(
          '${account['numeroCuenta']}',
          style: textTheme.bodyMedium?.copyWith(color: mutedInk),
        ),
        const SizedBox(height: AppSpace.lg),
        LabeledValue(
          'Disponible',
          MoneyFormat.mxn(account['saldoDisponible']),
          style: textTheme.headlineSmall,
        ),
        const SizedBox(height: AppSpace.md),
        LabeledValue('Retenido', MoneyFormat.mxn(account['saldoRetenido'])),
        if (active) ...[
          const SizedBox(height: AppSpace.lg),
          FilledButton.icon(
            onPressed: _busy ? null : () => _assignBalance(account),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Asignar saldo'),
          ),
        ],
        // El servidor no reactiva cuentas de un cliente inactivo.
        if (active || widget.client['activo'] == true) ...[
          SizedBox(height: active ? AppSpace.sm : AppSpace.lg),
          _stateButton(
            active: active,
            label: active ? 'Desactivar cuenta' : 'Reactivar cuenta',
            onPressed: () =>
                _setActive(!active, account: account['numeroCuenta'] as String),
          ),
        ],
      ],
    );
  }

  Widget _access() {
    if (widget.client['activo'] case final bool active) {
      return ManagementCard(
        children: [
          Text(
            'Acceso del cliente',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            active
                ? 'Puede iniciar sesión y usar sus cuentas activas.'
                : 'No puede iniciar sesión hasta que lo reactives.',
          ),
          const SizedBox(height: AppSpace.lg),
          _stateButton(
            active: active,
            label: active
                ? 'Desactivar cliente y cuentas'
                : 'Reactivar cliente',
            onPressed: () => _setActive(!active),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  /// Quitar acceso se distingue en rojo; devolverlo es la acción principal.
  Widget _stateButton({
    required bool active,
    required String label,
    required VoidCallback onPressed,
  }) => active
      ? OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: errorOnSurface,
            side: BorderSide(color: errorOnSurface.withValues(alpha: 0.45)),
          ),
          onPressed: _busy ? null : onPressed,
          icon: const Icon(Icons.block_rounded),
          label: Text(label),
        )
      : FilledButton.icon(
          onPressed: _busy ? null : onPressed,
          icon: const Icon(Icons.restart_alt_rounded),
          label: Text(label),
        );
}

/// Datos que el ejecutivo debe revisar antes de confirmar.
class _DialogSummary extends StatelessWidget {
  const _DialogSummary({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpace.lg),
    decoration: BoxDecoration(
      color: paper,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpace.md),
          child,
        ],
      ],
    ),
  );
}
