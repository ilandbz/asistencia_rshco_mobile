class AppVersionInfo {
  final bool success;
  final String latestVersion;
  final int versionCode;
  final int minVersionCode;
  final bool forceUpdate;
  final String downloadUrl;
  final String releaseNotes;

  const AppVersionInfo({
    required this.success,
    required this.latestVersion,
    required this.versionCode,
    required this.minVersionCode,
    required this.forceUpdate,
    required this.downloadUrl,
    required this.releaseNotes,
  });

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    return AppVersionInfo(
      success: json['success'] ?? true,
      latestVersion: json['latest_version']?.toString() ?? '1.0.0',
      versionCode: int.tryParse(json['version_code']?.toString() ?? '1') ?? 1,
      minVersionCode: int.tryParse(json['min_version_code']?.toString() ?? '1') ?? 1,
      forceUpdate: json['force_update'] == true,
      downloadUrl: json['download_url']?.toString() ?? '',
      releaseNotes: json['release_notes']?.toString() ?? 'Nueva actualización disponible.',
    );
  }
}
