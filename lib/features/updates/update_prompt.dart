import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../services/updates/release_info.dart';
import '../../services/updates/update_installer.dart';
import '../common/glass_overlays.dart';

enum UpdatePromptAction { close, viewRelease }

Future<void> promptUpdateAvailable(
  BuildContext context,
  WidgetRef ref,
  ReleaseInfo release,
) async {
  final action = await showDialog<UpdatePromptAction>(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: Text(release.name),
      content: Text('Version ${release.version} is available.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, UpdatePromptAction.close),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, UpdatePromptAction.viewRelease),
          child: const Text('Update now'),
        ),
      ],
    ),
  );
  await ref.read(updateControllerProvider.notifier).dismiss();
  if (!context.mounted) return;
  if (action == UpdatePromptAction.viewRelease) {
    await installUpdate(context, release.url);
  }
}

Future<void> showUpToDateDialog(BuildContext context, String? version) =>
    showDialog<void>(
      context: context,
      builder: (context) => GlassAlertDialog(
        title: const Text("You're up to date"),
        content: Text(
          version == null
              ? 'Spotifin is up to date.'
              : 'Spotifin $version is the latest version.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
