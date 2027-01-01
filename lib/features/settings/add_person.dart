import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';

/// Lets the owner sign someone else up without opening Jellyfin.
Future<void> addPerson(BuildContext context, WidgetRef ref) async {
  final session = ref.read(appControllerProvider).session;
  if (session == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final client = ref.read(jellyfinClientProvider);
  var name = '';
  var password = '';
  final create = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Add a person'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Username'),
              onChanged: (value) => name = value,
            ),
            TextField(
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password (at least 8 characters)',
              ),
              onChanged: (value) => password = value,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Create'),
        ),
      ],
    ),
  );
  if (create != true) return;
  if (name.trim().isEmpty || password.length < 8) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Enter a username and 8 or more characters.'),
      ),
    );
    return;
  }
  try {
    await client.createUser(session, name.trim(), password);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${name.trim()} can now sign in with server ${session.serverUrl}',
        ),
      ),
    );
  } catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Could not add: $error')));
  }
}
