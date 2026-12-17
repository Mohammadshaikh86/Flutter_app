import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:contacts_manager/domain/entities/sync_operation.dart';
import 'package:contacts_manager/presentation/providers/sync_status_controller.dart';

class SyncQueueSheet extends ConsumerWidget {
  const SyncQueueSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(syncSummaryProvider);
    final isOnline = ref.watch(connectivityStatusProvider).value ?? true;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isOnline ? Icons.sync : Icons.cloud_off,
                  color: isOnline ? scheme.primary : scheme.error,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sync Queue',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            summaryAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Unable to load sync queue: $err'),
              ),
              data: (summary) {
                if (summary.operations.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.cloud_done_outlined,
                          size: 44,
                          color: scheme.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'All local changes are synced',
                          style: theme.textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                return Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${summary.pendingCount} pending · ${summary.failedCount} failed',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: summary.operations.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final op = summary.operations[index];
                            return _SyncOperationCard(op: op);
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: (!isOnline || summary.isSyncing)
                            ? null
                            : () async {
                                await ref
                                    .read(syncAutoFlushControllerProvider.notifier)
                                    .retryFailed();
                              },
                        icon: summary.isSyncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync),
                        label: Text(
                          !isOnline
                              ? 'Waiting for Connection'
                              : summary.isSyncing
                                  ? 'Syncing...'
                                  : 'Retry All Now',
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncOperationCard extends StatelessWidget {
  const _SyncOperationCard({required this.op});

  final SyncOperation op;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final opLabel = switch (op.type) {
      SyncOperationType.create => 'Create Contact',
      SyncOperationType.update => 'Update Contact',
      SyncOperationType.delete => 'Delete Contact',
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: op.hasFailed
            ? scheme.errorContainer.withValues(alpha: 0.35)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  opLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                op.hasFailed ? 'Retries: ${op.retryCount}' : 'Pending',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: op.hasFailed ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (op.lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              op.lastError!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
