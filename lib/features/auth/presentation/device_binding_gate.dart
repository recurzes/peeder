import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/peeder_buttons.dart';
import '../data/auth_error_mapper.dart';
import '../providers/auth_providers.dart';
import 'unlinked_device_screen.dart';

/// Gates authenticated access by streaming `/users/{uid}/boundDeviceId`.
///
/// - Loading → centered progress indicator.
/// - Error → readable error message with Retry and Sign Out actions.
/// - Empty / `null` `boundDeviceId` → [UnlinkedDeviceScreen].
/// - Non-empty `boundDeviceId` → [AppShell].
class DeviceBindingGate extends ConsumerWidget {
  const DeviceBindingGate({
    super.key,
    required this.user,
  });

  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boundDeviceAsync = ref.watch(boundDeviceIdProvider);

    return boundDeviceAsync.when(
      loading: () => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _DeviceBindingErrorScreen(
        message: AuthErrorMapper.map(error),
        onRetry: () => ref.invalidate(boundDeviceIdProvider),
        onSignOut: () => unawaited(ref.read(authRepositoryProvider).signOut()),
      ),
      data: (boundDeviceId) {
        if (boundDeviceId == null || boundDeviceId.trim().isEmpty) {
          return UnlinkedDeviceScreen(
            uid: user.uid,
            email: user.email,
          );
        }
        return const AppShell();
      },
    );
  }
}

class _DeviceBindingErrorScreen extends StatelessWidget {
  const _DeviceBindingErrorScreen({
    required this.message,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Peeder')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: AppSpacing.screenPadding,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 48,
                    color: statusColors.fault,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Unable to check feeder link',
                    style: textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    message,
                    style: textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  PeederPrimaryButton(
                    label: 'Retry',
                    icon: Icons.refresh_rounded,
                    onPressed: onRetry,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onSignOut,
                    icon: const Icon(Icons.logout_rounded, size: 22),
                    label: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
