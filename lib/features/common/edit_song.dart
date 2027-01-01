import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/providers.dart';
import '../../storage/database.dart';

Future<void> editSong(BuildContext context, WidgetRef ref, Track track) async {
  final session = ref.read(appControllerProvider).session;
  if (session == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final client = ref.read(jellyfinClientProvider);
  final artwork = ref.read(artworkStoreProvider);
  final controller = ref.read(appControllerProvider.notifier);
  var name = track.name;
  var genre = (jsonDecode(track.labels) as List<dynamic>).join(', ');
  Uint8List? cover;
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Edit song'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (value) => name = value,
              ),
              TextFormField(
                initialValue: genre,
                decoration: const InputDecoration(
                  labelText: 'Genre (melody, dance, sad...)',
                ),
                onChanged: (value) => genre = value,
              ),
              const SizedBox(height: 12),
              if (cover != null) Image.memory(cover!, height: 120),
              TextButton.icon(
                icon: const Icon(Icons.image_rounded),
                label: const Text('Choose cover'),
                onPressed: () async {
                  final image = await ImagePicker().pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 1000,
                    imageQuality: 88,
                  );
                  if (image == null) return;
                  final bytes = await image.readAsBytes();
                  if (context.mounted) setState(() => cover = bytes);
                },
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
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (save != true || name.trim().isEmpty) return;
  final coverItemId = track.albumId ?? track.id;
  try {
    await client.updateSong(
      session,
      track.id,
      name: name.trim(),
      genre: genre.trim(),
      coverItemId: coverItemId,
      cover: cover,
    );
    if (cover != null) {
      await artwork.evict(
        '${session.serverId}.${session.userId}',
        coverItemId,
      );
      PaintingBinding.instance.imageCache.clear();
    }
    await controller.refresh(force: true);
    messenger.showSnackBar(
      const SnackBar(content: Text('Saved. Reopen the app to see a new cover.')),
    );
  } catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Could not save: $error')));
  }
}
