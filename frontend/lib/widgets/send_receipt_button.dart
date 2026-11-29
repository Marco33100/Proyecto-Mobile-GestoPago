import 'package:flutter/material.dart';

import '../services/payment_api_service.dart';
import '../theme.dart';
import 'status_message.dart';

/// Envía el comprobante de una compra exitosa al correo del cliente. El
/// servidor decide el destinatario: siempre el correo de la sesión.
class SendReceiptButton extends StatefulWidget {
  const SendReceiptButton({
    super.key,
    required this.api,
    required this.paymentId,
  });

  final PaymentApiService api;
  final Object? paymentId;

  @override
  State<SendReceiptButton> createState() => _SendReceiptButtonState();
}

class _SendReceiptButtonState extends State<SendReceiptButton> {
  bool _busy = false;
  String? _sentTo;
  String? _error;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _sentTo = null;
      _error = null;
    });
    try {
      final data = await widget.api.request('/api/pagos/comprobante', {
        'pagoId': widget.paymentId,
      });
      if (mounted) setState(() => _sentTo = data['correo']?.toString() ?? '');
    } on PaymentFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: _busy ? null : _send,
        icon: const Icon(Icons.mail_outline_rounded),
        label: Text(_busy ? 'Enviando…' : 'Enviar a mi correo'),
      ),
      if (_sentTo case final email?) ...[
        const SizedBox(height: AppSpace.md),
        StatusMessage(
          icon: Icons.mark_email_read_outlined,
          message:
              'Comprobante enviado a $email. Si no lo ves, revisa tu correo no deseado.',
        ),
      ],
      if (_error case final error?) ...[
        const SizedBox(height: AppSpace.md),
        StatusMessage(
          icon: Icons.error_outline_rounded,
          tone: StatusTone.error,
          message: error,
        ),
      ],
    ],
  );
}
