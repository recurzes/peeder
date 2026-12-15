import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/async_state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/data/auth_error_mapper.dart';
import '../domain/activity_log.dart';
import '../providers/history_providers.dart';
import 'widgets/log_item_card.dart';

/// Live, newest-first Activity History screen matching Figma `08 History`
/// (`6:380` Light / `6:731` Dark).
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(activityLogsProvider);
    final selectedFilter = ref.watch(historyFilterProvider);
    final now = ref.watch(historyNowProvider)();

    return logsAsync.when(
      loading: () => const LoadingView(
        message: 'Loading activity history...',
      ),
      error: (error, _) => ErrorStateView(
        title: 'Unable to load activity history',
        message: AuthErrorMapper.map(error),
        onRetry: () => ref.invalidate(activityLogsProvider),
      ),
      data: (logs) {
        final filtered = filterLogsByCategory(logs, selectedFilter);
        final groups = groupLogsByDay(filtered, now: now);
        final textTheme = Theme.of(context).textTheme;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  for (var i = 0; i < HistoryFilterCategory.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.sm),
                    _HistoryFilterChip(
                      category: HistoryFilterCategory.values[i],
                      selected:
                          HistoryFilterCategory.values[i] == selectedFilter,
                      onTap: () {
                        ref
                            .read(historyFilterProvider.notifier)
                            .select(HistoryFilterCategory.values[i]);
                      },
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: logs.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.history_rounded,
                      title: 'No activity recorded yet',
                      message:
                          'Scheduled meals, manual feeds, water refills, and '
                          'safety alerts will appear here automatically.',
                    )
                  : filtered.isEmpty
                  ? EmptyStateView(
                      icon: Icons.filter_list_off_rounded,
                      title: 'No ${selectedFilter.label.toLowerCase()} events yet',
                      message:
                          'No matching activity has been recorded in the latest '
                          '30 feeder logs.',
                      action: OutlinedButton(
                        onPressed: () {
                          ref
                              .read(historyFilterProvider.notifier)
                              .select(HistoryFilterCategory.all);
                        },
                        child: const Text('Show all activity'),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xl,
                      ),
                      children: [
                        for (var g = 0; g < groups.length; g++) ...[
                          if (g > 0) const SizedBox(height: AppSpacing.lg),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                groups[g].label,
                                style: textTheme.titleMedium,
                              ),
                              Text(
                                '${groups[g].logs.length} ${groups[g].logs.length == 1 ? 'event' : 'events'}',
                                style: textTheme.labelSmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          for (final log in groups[g].logs) ...[
                            LogItemCard(
                              key: ValueKey<String>(log.id),
                              log: log,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _HistoryFilterChip extends StatelessWidget {
  const _HistoryFilterChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final HistoryFilterCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppSpacing.borderRadiusFull,
      child: StatusBadge(
        label: category.label,
        tone: selected ? StatusTone.primary : StatusTone.neutral,
      ),
    );
  }
}
