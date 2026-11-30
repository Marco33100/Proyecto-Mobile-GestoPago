import 'package:flutter/material.dart';

import '../theme.dart';
import 'surfaces.dart';

/// Encabezado: quién es, su rol y si la cuenta está activa.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.name,
    required this.email,
    required this.role,
    required this.active,
    this.action,
  });

  final String name;
  final String email;
  final String role;
  final bool? active;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkPanel(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: warmSurface,
            foregroundColor: ink,
            child: Text(
              initialsOf(name),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
            ),
          ),
          const SizedBox(width: AppSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: textTheme.titleLarge?.copyWith(color: warmSurface),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(color: onInkMuted),
                ),
                const SizedBox(height: AppSpace.md),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    _Tag(text: role),
                    if (active != null)
                      _Tag(
                        text: active! ? 'Activo' : 'Inactivo',
                        icon: active!
                            ? Icons.check_circle_rounded
                            : Icons.block_rounded,
                      ),
                  ],
                ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: warmSurface.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: warmSurface),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: warmSurface),
        ),
      ],
    ),
  );
}
