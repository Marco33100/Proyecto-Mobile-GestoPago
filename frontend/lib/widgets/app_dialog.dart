import 'package:flutter/material.dart';

import '../theme.dart';
import 'surfaces.dart';

/// Diálogo de la app: ícono, título, mensaje, contenido opcional y dos
/// acciones. Devuelve `true` al confirmar, salvo que [onConfirm] decida.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.child,
    this.cancelLabel = 'Volver',
    this.confirmLabel = 'Confirmar',
    this.onConfirm,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? child;
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback? onConfirm;

  /// Acción que quita acceso o rechaza algo: se distingue en color.
  final bool danger;

  static const _width = 420.0;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final confirm = FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        backgroundColor: danger ? errorOnSurface : null,
      ),
      onPressed: onConfirm ?? () => Navigator.pop(context, true),
      child: Text(confirmLabel, textAlign: TextAlign.center),
    );
    final cancel = OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
      onPressed: () => Navigator.pop(context),
      child: Text(cancelLabel, textAlign: TextAlign.center),
    );
    // Etiquetas largas o teléfono angosto: botones apilados, el principal arriba.
    final stacked =
        confirmLabel.length > 16 || MediaQuery.sizeOf(context).width < 380;
    return AlertDialog(
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      title: Row(
        children: [
          IconBadge(
            icon: icon,
            size: 44,
            background: danger ? errorSurface : sage,
            foreground: danger ? errorOnSurface : ink,
          ),
          const SizedBox(width: AppSpace.lg),
          Expanded(child: Text(title, style: textTheme.titleLarge)),
        ],
      ),
      content: SizedBox(
        width: _width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?child,
            if (child != null && message != null)
              const SizedBox(height: AppSpace.lg),
            if (message case final message?)
              Text(message, style: textTheme.bodyLarge),
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: _width,
          child: stacked
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    confirm,
                    const SizedBox(height: AppSpace.sm),
                    cancel,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: cancel),
                    const SizedBox(width: AppSpace.md),
                    Expanded(child: confirm),
                  ],
                ),
        ),
      ],
    );
  }
}
