import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/notifications/fcm_providers.dart';
import '../../../core/notifications/fcm_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/peeder_buttons.dart';
import '../data/auth_error_mapper.dart';
import '../providers/auth_providers.dart';
import 'device_binding_gate.dart';
import 'sign_in_screen.dart';

/// Top-level authentication routing gate watching [authStateProvider].
///
/// Automatically restores persisted Firebase Auth sessions across app restarts,
/// syncs the device's FCM token when signed in, and routes notification taps
/// (terminated and background) to the target [AppShell] tab:
/// - Loading → centered progress indicator.
/// - Signed out (`null`) → [SignInScreen].
/// - Signed in ([User]) → [DeviceBindingGate].
class AuthGate extends ConsumerStatefulWidget {
  const AuthGate({super.key});

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_bindNotifications);
  }

  Future<void> _bindNotifications() async {
    if (!mounted) {
      return;
    }
    await ref.read(fcmServiceProvider).bindNotificationTaps(
      onSelectTab: (tabIndex) {
        if (!mounted) {
          return;
        }
        ref.read(selectedTabProvider.notifier).setTab(tabIndex);
      },
      onForegroundMessage: _handleForegroundMessage,
    );
  }

  void _handleForegroundMessage(PushNotificationPayload payload) {
    if (!mounted) {
      return;
    }
    final title = payload.title?.trim();
    final body = payload.body?.trim();
    final text = switch ((title, body)) {
      (final String t?, final String b?) when t.isNotEmpty && b.isNotEmpty =>
        '$t — $b',
      (final String t?, _) when t.isNotEmpty => t,
      (_, final String b?) when b.isNotEmpty => b,
      _ => null,
    };
    if (text == null) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<User?>>(authStateProvider, (previous, next) {
      final user = next.asData?.value;
      if (user != null) {
        unawaited(ref.read(fcmServiceProvider).syncTokenForUser(user.uid));
      } else if (next.hasValue) {
        ref.read(fcmServiceProvider).stopTokenSync();
      }
    });

    final authStateAsync = ref.watch(authStateProvider);
    final currentUser = authStateAsync.asData?.value;
    if (currentUser != null) {
      unawaited(ref.read(fcmServiceProvider).syncTokenForUser(currentUser.uid));
    }

    return authStateAsync.when(
      loading: () => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _AuthGateErrorScreen(
        message: AuthErrorMapper.map(error),
        onRetry: () => ref.invalidate(authStateProvider),
      ),
      data: (user) {
        if (user == null) {
          return const SignInScreen();
        }
        return DeviceBindingGate(user: user);
      },
    );
  }
}

class _AuthGateErrorScreen extends StatelessWidget {
  const _AuthGateErrorScreen({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    return Scaffold(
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
                    Icons.error_outline_rounded,
                    size: 48,
                    color: statusColors.fault,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Authentication unavailable',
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
