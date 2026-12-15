import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/notifications/fcm_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/peeder_buttons.dart';
import '../data/auth_error_mapper.dart';
import '../providers/auth_providers.dart';

/// Shown to signed-in users whose `/users/{uid}/boundDeviceId` has not yet
/// been provisioned in Firebase Console. Aligned with Figma `03 No Feeder Linked`
/// (`4:161`).
class UnlinkedDeviceScreen extends ConsumerStatefulWidget {
  const UnlinkedDeviceScreen({
    super.key,
    required this.uid,
    this.email,
  });

  final String uid;
  final String? email;

  @override
  ConsumerState<UnlinkedDeviceScreen> createState() =>
      _UnlinkedDeviceScreenState();
}

class _UnlinkedDeviceScreenState extends ConsumerState<UnlinkedDeviceScreen> {
  bool _isSigningOut = false;

  Future<void> _copyUid() async {
    await Clipboard.setData(ClipboardData(text: widget.uid));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('User ID copied to clipboard')),
      );
  }

  void _checkAgain() {
    ref.invalidate(boundDeviceIdProvider);
  }

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }
    setState(() {
      _isSigningOut = true;
    });
    try {
      await signOutWithFcmCleanup(ref);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(AuthErrorMapper.map(error))),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isSigningOut = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xxl,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Soft circular link illustration
                  Center(
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        color: statusColors.primarySoft,
                        shape: BoxShape.circle,
                      ),
                      child: Transform.rotate(
                        angle: -math.pi / 4,
                        child: Icon(
                          Icons.link_rounded,
                          size: 56,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  Text(
                    'No feeder linked yet',
                    style: textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Ask your project admin to link a feeder to this account. '
                    'Share your user ID below.',
                    style: textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Dashed User ID card
                  DashedBorderBox(
                    borderColor: statusColors.border,
                    backgroundColor: colorScheme.surface,
                    child: Row(
                      children: [
                        Icon(
                          Icons.person_outline_rounded,
                          size: 20,
                          color: statusColors.textMuted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'YOUR USER ID',
                                style: textTheme.labelSmall?.copyWith(
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(height: 2),
                              SelectableText(
                                widget.uid,
                                style: textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        TextButton(
                          onPressed: _copyUid,
                          style: TextButton.styleFrom(
                            textStyle: textTheme.labelMedium,
                          ),
                          child: const Text('Copy'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  PeederPrimaryButton(
                    label: 'Check again',
                    icon: Icons.refresh_rounded,
                    onPressed: _isSigningOut ? null : _checkAgain,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isSigningOut ? null : _signOut,
                    icon: _isSigningOut
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.logout_rounded, size: 22),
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
