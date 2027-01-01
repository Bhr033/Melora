import 'version_comparison.dart';

class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.name,
    required this.url,
    required this.publishedAt,
  });

  factory ReleaseInfo.fromGitHub(Map<String, dynamic> json) {
    final tag = json['tag_name'];
    if (tag is! String || normalizeVersion(tag).isEmpty) {
      throw const FormatException('Release tag is missing');
    }
    final url = json['html_url'];
    if (url is! String || url.isEmpty) {
      throw const FormatException('Release URL is missing');
    }
    final version = normalizeVersion(tag);
    final title = (json['name'] as String?)?.trim();
    final publishedAt = json['published_at'];
    return ReleaseInfo(
      version: version,
      name: title == null || title.isEmpty ? 'Spotifin $version' : title,
      // Link straight to the APK, so one tap downloads it.
      url: _apkUrl(json) ?? url,
      publishedAt: publishedAt is String
          ? DateTime.tryParse(publishedAt)
          : null,
    );
  }

  static String? _apkUrl(Map<String, dynamic> json) {
    final assets = json['assets'];
    if (assets is! List) return null;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final link = asset['browser_download_url'];
      if (link is String && link.endsWith('.apk')) return link;
    }
    return null;
  }

  final String version;
  final String name;
  final String url;
  final DateTime? publishedAt;
}
