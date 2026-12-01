import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/api_endpoints.dart';
import '../network/dio_client.dart';
import '../theme/app_theme.dart';
import 'app_version_model.dart';

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return AppUpdateService(dioClient: dioClient);
});

class AppUpdateService {
  final DioClient dioClient;

  AppUpdateService({required this.dioClient});

  /// Verifica si existe una versión más reciente o si la actual ha quedado obsoleta
  Future<AppVersionInfo?> checkUpdate() async {
    try {
      final response = await dioClient.get(ApiEndpoints.appVersion);
      if (response.data != null && response.data is Map<String, dynamic>) {
        final serverInfo = AppVersionInfo.fromJson(response.data as Map<String, dynamic>);
        
        final packageInfo = await PackageInfo.fromPlatform();
        final currentBuildNumber = int.tryParse(packageInfo.buildNumber) ?? 1;

        debugPrint('AppUpdateService: Version local=$currentBuildNumber (${packageInfo.version}), Servidor=${serverInfo.versionCode} (${serverInfo.latestVersion})');

        // Si el versionCode del servidor es estrictamente mayor que el instalado
        if (serverInfo.versionCode > currentBuildNumber) {
          return serverInfo;
        }
      }
    } catch (e) {
      debugPrint('AppUpdateService Error: $e');
    }
    return null;
  }

  /// Muestra el modal de actualización
  void showUpdateDialog(BuildContext context, AppVersionInfo versionInfo) {
    showDialog(
      context: context,
      barrierDismissible: !versionInfo.forceUpdate,
      builder: (dialogCtx) {
        return _UpdateModalWidget(versionInfo: versionInfo);
      },
    );
  }
}

class _UpdateModalWidget extends StatefulWidget {
  final AppVersionInfo versionInfo;

  const _UpdateModalWidget({required this.versionInfo});

  @override
  State<_UpdateModalWidget> createState() => _UpdateModalWidgetState();
}

class _UpdateModalWidgetState extends State<_UpdateModalWidget> {
  bool _isDownloading = false;
  String _progressText = '0%';
  double _progressValue = 0.0;
  String? _errorMessage;
  String? _downloadedFilePath;

  Future<void> _iniciarActualizacion() async {
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _progressText = 'Iniciando descarga...';
      _progressValue = 0.0;
    });

    try {
      // 1. Solicitar permiso para instalar paquetes si es Android
      if (Platform.isAndroid) {
        final status = await Permission.requestInstallPackages.status;
        if (!status.isGranted) {
          final res = await Permission.requestInstallPackages.request();
          if (!res.isGranted) {
            // Intentar abrir configuración si fue denegado permanentemente
            await openAppSettings();
          }
        }
      }

      // 2. Directorio temporal seguro
      final tempDir = await getTemporaryDirectory();
      final apkPath = '${tempDir.path}/rshco_update_${widget.versionInfo.versionCode}.apk';
      _downloadedFilePath = apkPath;

      // Si ya existe el archivo descargado previamente y coincide de tamaño, limpiarlo para descargar limpio
      final file = File(apkPath);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }

      // 3. Descargar APK con Dio mostrando progreso exacto
      final dio = Dio();
      await dio.download(
        widget.versionInfo.downloadUrl,
        apkPath,
        onReceiveProgress: (received, total) {
          if (total != -1 && mounted) {
            final progress = (received / total).clamp(0.0, 1.0);
            setState(() {
              _progressValue = progress;
              _progressText = '${(progress * 100).toInt()}% (${(received / (1024 * 1024)).toStringAsFixed(1)} MB / ${(total / (1024 * 1024)).toStringAsFixed(1)} MB)';
            });
          }
        },
      );

      if (!mounted) return;

      setState(() {
        _progressText = 'Abriendo instalador del sistema...';
        _progressValue = 1.0;
      });

      // 4. Abrir el instalador nativo de Android
      final result = await OpenFilex.open(
        apkPath,
        type: 'application/vnd.android.package-archive',
      );

      if (result.type != ResultType.done) {
        // Si por alguna razón de permisos el instalador no se abrió, ofrecer link directo en navegador
        setState(() {
          _errorMessage = 'No se pudo abrir el instalador automáticamente (${result.message}). Puedes descargarla directamente con el botón de abajo.';
          _isDownloading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Error en la descarga: $e';
        _isDownloading = false;
      });
    }
  }

  Future<void> _abrirEnNavegador() async {
    final uri = Uri.parse(widget.versionInfo.downloadUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: !widget.versionInfo.forceUpdate && !_isDownloading,
      child: AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.system_update_rounded, color: AppColors.primary, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.versionInfo.forceUpdate ? 'Actualización Obligatoria' : 'Nueva Versión Disponible',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'Versión ${widget.versionInfo.latestVersion}',
                    style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Text(
                widget.versionInfo.forceUpdate
                    ? 'Tu versión actual ya no es compatible. Para continuar utilizando la aplicación debes instalar la nueva versión.'
                    : 'Hay una nueva actualización disponible con mejoras importantes de seguridad y funcionalidad.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: isDark ? const Color(0xFF94A3B8) : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Novedades:',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.versionInfo.releaseNotes,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              if (_isDownloading) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: _progressValue > 0 ? _progressValue : null,
                  backgroundColor: AppColors.primary.withOpacity(0.15),
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _progressText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: const TextStyle(fontSize: 12, color: AppColors.error, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: _abrirEnNavegador,
                  icon: const Icon(Icons.open_in_browser_rounded, size: 16),
                  label: const Text('Descargar desde el navegador'),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actions: [
          if (!widget.versionInfo.forceUpdate && !_isDownloading)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Más tarde'),
            ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _isDownloading
                ? null
                : () {
                    if (_downloadedFilePath != null && File(_downloadedFilePath!).existsSync()) {
                      OpenFilex.open(_downloadedFilePath!, type: 'application/vnd.android.package-archive');
                    } else {
                      _iniciarActualizacion();
                    }
                  },
            child: Text(_isDownloading ? 'Descargando...' : 'Actualizar Ahora'),
          ),
        ],
      ),
    );
  }
}
