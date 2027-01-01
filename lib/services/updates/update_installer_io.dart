import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

const _channel = MethodChannel('melora/update');

/// On Android, downloads the APK inside the app and opens the installer.
Future<void> installUpdate(BuildContext context, String url) async {
  if (!Platform.isAndroid || !url.endsWith('.apk')) {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<double?>(null);
  final dialog = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Downloading update'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, value, _) => LinearProgressIndicator(value: value),
        ),
      ),
    ),
  );
  navigator.push(dialog);
  final client = http.Client();
  String? error;
  String? path;
  try {
    final folder = Directory('${(await getTemporaryDirectory()).path}/updates');
    await folder.create(recursive: true);
    final file = File('${folder.path}/update.apk');
    final response = await client
        .send(http.Request('GET', Uri.parse(url)))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) throw const HttpException('Bad response');
    final total = response.contentLength;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        sink.add(chunk);
        received += chunk.length;
        if (total != null && total > 0) progress.value = received / total;
      }
    } finally {
      await sink.close();
    }
    path = file.path;
  } catch (_) {
    error = 'Download failed. Check your internet and try again.';
  } finally {
    client.close();
  }
  navigator.removeRoute(dialog);
  if (path != null) {
    try {
      final started = await _channel.invokeMethod<bool>('install', path);
      if (started != true) {
        error = 'Allow installs for this app, go back, and tap update again.';
      }
    } catch (_) {
      error = 'Could not open the installer.';
    }
  }
  if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
}
