import 'package:flutter/material.dart';

import '../models/catalog.dart';
import '../theme.dart';
import '../utils/display_format.dart';
import '../utils/money_format.dart';

/// Ticket de un pago: resultado y todos sus datos. Es el mismo al terminar de
/// pagar y al abrirlo desde los movimientos.
class PaymentTicket extends StatelessWidget {
  const PaymentTicket({super.key, required this.payment});

  final Map<String, dynamic> payment;

  // Sin estado (servidor anterior al filtro) solo llegaban compras exitosas.
  String get _state => textOf(payment['estado'] ?? 'APLICADO');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutcomeCard(
        style: OutcomeStyle.of(_state),
        title: _title,
        description: _description,
        // Confirmación visual: el importe cobrado, grande, solo si se aplicó.
        amount: _state == 'APLICADO'
            ? MoneyFormat.totalMxn(
                    payment['monto'],
                    payment['comisionCliente'] ?? 0,
                  ) ??
                  MoneyFormat.mxn(payment['monto'])
            : null,
        detail: textOf(payment['aviso']).isEmpty
            ? null
            : textOf(payment['aviso']),
      ),
      const SizedBox(height: 16),
      PaymentDetails(payment: payment),
    ],
  );

  String get _title => switch (_state) {
    'APLICADO' => 'Compra exitosa',
    'PREPARADO' => 'Revisa tu pago',
    'ENVIADO' || 'PENDIENTE' || 'REVISION' => 'Compra pendiente',
    'RECHAZADO' => 'Compra rechazada',
    'EXPIRADO' => 'Solicitud vencida',
    _ => 'Estamos verificando tu pago',
  };

  // El aviso del servidor se muestra aparte, debajo de esta descripción.
  String get _description {
    return switch (_state) {
      'APLICADO' => 'Gestopago confirmó tu compra.',
      'PREPARADO' =>
        'Aún no se ha cobrado. Revisa los datos y autoriza para continuar.',
      'ENVIADO' || 'PENDIENTE' => 'Aún no tenemos el resultado de tu pago.',
      'REVISION' => 'El pago requiere revisión. No lo envíes de nuevo.',
      // La causa la explica el aviso del servidor, debajo.
      'RECHAZADO' => 'Tu pago no se realizó.',
      'EXPIRADO' => 'La solicitud venció antes de completarse.',
      _ => 'Consulta nuevamente para conocer el resultado confirmado.',
    };
  }
}

class PaymentDetails extends StatefulWidget {
  const PaymentDetails({super.key, required this.payment});

  final Map<String, dynamic> payment;

  @override
  State<PaymentDetails> createState() => _PaymentDetailsState();
}

class _PaymentDetailsState extends State<PaymentDetails> {
  bool _revealPin = false;

  @override
  Widget build(BuildContext context) {
    final payment = widget.payment;
    final lines = <Widget>[];
    void add(String label, Object? value, {bool money = false}) {
      if (value == null || value.toString().trim().isEmpty) return;
      lines.add(
        DetailLine(
          label: label,
          value: money ? MoneyFormat.mxn(value) : value.toString(),
        ),
      );
    }

    add('Servicio', payment['concepto']);
    add('Cuenta', maskAccount(payment['numeroCuenta']));
    add('Importe', payment['monto'], money: true);
    add('Comisión', payment['comisionCliente'], money: true);
    if (payment['monto'] != null && payment['comisionCliente'] != null) {
      final total = MoneyFormat.totalMxn(
        payment['monto'],
        payment['comisionCliente'],
      );
      if (total != null) {
        lines.add(DetailLine(label: 'Total', value: total, emphasis: true));
      }
    }
    add('Teléfono', payment['telefono']);
    add('Referencia', payment['referencia']);
    add(
      'Saldo informado del servicio',
      payment['saldoReferencia'],
      money: true,
    );
    add('Fecha y hora', formatDateTime(payment['fecha']));
    add('Transacción', payment['idTransaccion']);
    add('Autorización', authorizationOf(payment));
    add('UPC', payment['upc']);
    add('Vigencia', formatDateTime(payment['venceEn']));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: warmSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: outlineColor),
      ),
      child: Column(
        children: [
          for (var index = 0; index < lines.length; index++) ...[
            if (index > 0) const Divider(height: 1),
            lines[index],
          ],
          if (textOf(payment['pin']).isNotEmpty) ...[
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('PIN de la tarjeta'),
              subtitle: Text(
                _revealPin ? textOf(payment['pin']) : 'Oculto por seguridad',
              ),
              trailing: IconButton(
                tooltip: _revealPin ? 'Ocultar PIN' : 'Mostrar PIN',
                onPressed: () => setState(() => _revealPin = !_revealPin),
                icon: Icon(
                  _revealPin
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ],
          if (textOf(payment['leyenda']).isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Leyenda',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(textOf(payment['leyenda'])),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class DetailLine extends StatelessWidget {
  const DetailLine({
    super.key,
    required this.label,
    required this.value,
    this.emphasis = false,
  });

  final String label;
  final String value;
  final bool emphasis;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: emphasis
                ? Theme.of(context).textTheme.titleMedium
                : Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: emphasis
                ? Theme.of(context).textTheme.titleMedium
                : Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    ),
  );
}

/// Aspecto de cada resultado: los cuatro que pide el negocio (exitosa,
/// rechazada, pendiente y error de comunicación) más la revisión previa.
class OutcomeStyle {
  const OutcomeStyle(this.icon, this.background, this.foreground);

  final IconData icon;
  final Color background;
  final Color foreground;

  static const success = OutcomeStyle(
    Icons.check_circle_rounded,
    successSurface,
    ink,
  );
  static const rejected = OutcomeStyle(
    Icons.cancel_rounded,
    errorSurface,
    errorOnSurface,
  );
  static const expired = OutcomeStyle(
    Icons.event_busy_rounded,
    errorSurface,
    errorOnSurface,
  );
  static const pending = OutcomeStyle(
    Icons.hourglass_top_rounded,
    terracottaSoft,
    terracotta,
  );
  static const communication = OutcomeStyle(Icons.wifi_off_rounded, sage, ink);
  static const review = OutcomeStyle(
    Icons.fact_check_outlined,
    warmSurface,
    terracotta,
  );

  static OutcomeStyle of(String state) => switch (state) {
    'APLICADO' => success,
    'RECHAZADO' => rejected,
    'EXPIRADO' => expired,
    'PREPARADO' => review,
    _ => pending,
  };
}

class OutcomeCard extends StatelessWidget {
  const OutcomeCard({
    super.key,
    required this.style,
    required this.title,
    required this.description,
    this.amount,
    this.detail,
  });

  final OutcomeStyle style;
  final String title;
  final String description;
  final String? amount;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: style.background,
          border: Border.all(color: style.foreground.withValues(alpha: .28)),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: .6, end: 1),
              duration: AppMotion.of(
                context,
                const Duration(milliseconds: 360),
              ),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Icon(style.icon, color: style.foreground, size: 44),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: style.foreground,
              ),
            ),
            if (amount != null) ...[
              const SizedBox(height: 4),
              Text(amount!, style: theme.textTheme.headlineMedium),
            ],
            const SizedBox(height: 6),
            Text(description, style: theme.textTheme.bodyMedium),
            if (detail != null) ...[
              const SizedBox(height: 12),
              Text(detail!, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}
