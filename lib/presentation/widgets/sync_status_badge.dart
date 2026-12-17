import 'package:flutter/material.dart';
import 'package:contacts_manager/domain/entities/contact.dart';

class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final SyncStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, icon, bg, fg) = switch (status) {
      SyncStatus.synced => (
          'Synced',
          Icons.cloud_done_outlined,
          scheme.secondaryContainer.withValues(alpha: 0.7),
          scheme.onSecondaryContainer,
        ),
      SyncStatus.pending => (
          'Pending',
          Icons.schedule,
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      SyncStatus.failed => (
          'Failed',
          Icons.error_outline,
          scheme.errorContainer,
          scheme.onErrorContainer,
        ),
    };

    return Semantics(
      label: 'Sync status: $label',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 13 : 15, color: fg),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
