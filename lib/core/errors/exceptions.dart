class AppException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? validationErrors;

  AppException({
    required this.message,
    this.statusCode,
    this.validationErrors,
  });

  @override
  String toString() => message;
}

class NetworkException extends AppException {
  NetworkException({super.message = 'Sin conexión a Internet. Verifique su red móvil o Wi-Fi.'})
      : super(statusCode: 0);
}

class UnauthorizedException extends AppException {
  UnauthorizedException({super.message = 'Su sesión ha expirado o las credenciales son inválidas.'})
      : super(statusCode: 401);
}

class UpgradeRequiredException extends AppException {
  UpgradeRequiredException({
    super.message = 'Esta versión de la aplicación ha quedado inactiva. Por favor actualice a la versión más reciente.',
  }) : super(statusCode: 426);
}

class ValidationException extends AppException {
  ValidationException({
    required super.message,
    Map<String, dynamic>? errors,
  }) : super(statusCode: 422, validationErrors: errors);

  /// Obtiene el primer mensaje de error para mostrar en toasts o banners rápidos
  String get firstErrorMessage {
    if (validationErrors == null || validationErrors!.isEmpty) return message;
    final firstEntry = validationErrors!.values.first;
    if (firstEntry is List && firstEntry.isNotEmpty) {
      return firstEntry.first.toString();
    }
    return firstEntry.toString();
  }
}

class ServerException extends AppException {
  ServerException({super.message = 'Error interno en los servidores de RSHCO. Intente más tarde.'})
      : super(statusCode: 500);
}

class UnknownException extends AppException {
  UnknownException({super.message = 'Ocurrió un error inesperado al procesar la solicitud.'});
}
