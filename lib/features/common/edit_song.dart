import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/providers.dart';
import '../../storage/database.dart';
import 'glass_overlays.dart';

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
      builder: (context, setState) => GlassAlertDialog(
        title: const Text('Edit song'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _FieldLabel('Song name'),
                TextFormField(
                  initialValue: name,
                  minLines: 1,
                  maxLines: 3,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDecoration(context, 'Song name'),
                  onChanged: (value) => name = value,
                ),
                const SizedBox(height: 20),
                const _FieldLabel('Genre'),
                TextFormField(
                  initialValue: genre,
                  decoration: _fieldDecoration(context, 'Melody, dance, sad'),
                  onChanged: (value) => genre = value,
                ),
                const SizedBox(height: 20),
                const _FieldLabel('Cover picture'),
                if (cover != null) ...[
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        cover!,
                        width: 120,
                        height: 120,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    cover == null ? 'Choose from gallery' : 'Change picture',
                  ),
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

/// A heading above a box, so it never overlaps the box or its neighbour.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

InputDecoration _fieldDecoration(BuildContext context, String hint) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(
        color: Theme.of(context).colorScheme.primary,
        width: 2,
      ),
    ),
  );
}
