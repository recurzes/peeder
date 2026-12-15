import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/auth_error_mapper.dart';
import '../providers/auth_providers.dart';

/// Shown to signed-in users whose `/users/{uid}/boundDeviceId` has not yet
/// been provisioned in Firebase Console.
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

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }
    setState(() {
      _isSigningOut = true;
    });
    try {
      await ref.read(authRepositoryProvider).signOut();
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
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Peeder'),
        actions: [
          IconButton(
            onPressed: _isSigningOut ? null : _signOut,
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: StatusBadge(
                      label: 'No feeder linked',
                      tone: StatusTone.warning,
                      icon: Icons.link_off_rounded,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'No feeder linked yet',
                    style: textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Your account does not have a feeder assigned yet. Share '
                    'your User ID below so an administrator can link your '
                    'feeder in the Firebase Console. This screen will open '
                    'automatically as soon as your feeder is linked.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Card(
                    child: Padding(
                      padding: AppSpacing.cardPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.email != null &&
                              widget.email!.trim().isNotEmpty) ...[
                            Text(
                              'Signed in as',
                              style: textTheme.labelMedium?.copyWith(
                                color: AppColors.inkSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(widget.email!, style: textTheme.titleMedium),
                            const SizedBox(height: AppSpacing.md),
                            const Divider(height: 1),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          Text(
                            'Your User ID (UID)',
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm + 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: AppSpacing.borderRadiusMd,
                              border: Border.all(color: AppColors.outline),
                            ),
                            child: SelectableText(
                              widget.uid,
                              style: textTheme.bodyLarge?.copyWith(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          FilledButton.icon(
                            onPressed: _copyUid,
                            icon: const Icon(Icons.copy_rounded),
                            label: const Text('Copy User ID'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: _isSigningOut ? null : _signOut,
                    icon: _isSigningOut
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.logout_rounded),
                    label: const Text('Sign Out'),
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
