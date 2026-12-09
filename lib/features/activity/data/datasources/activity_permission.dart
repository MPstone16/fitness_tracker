import 'package:permission_handler/permission_handler.dart';

/// Pide al usuario los permisos necesarios antes de leer los sensores.
typedef PermissionRequester = Future<bool> Function();

/// Solicita en tiempo de ejecución el permiso de actividad física
/// (`android.permission.ACTIVITY_RECOGNITION`, Android 10+).
/// Debe estar declarado también en AndroidManifest.xml.
Future<bool> requestActivityPermission() async {
  final status = await Permission.activityRecognition.request();
  return status.isGranted;
}
