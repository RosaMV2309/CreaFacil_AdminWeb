/// Lectura estricta del JSON de la API: si falta un campo o tiene otro tipo,
/// lanza [FormatException] (el repositorio la convierte en un error claro).
abstract final class LectorJson {
  static Map<String, Object?> mapa(Object? json) {
    if (json is Map) {
      return json.cast<String, Object?>();
    }
    throw const FormatException('Se esperaba un objeto JSON');
  }

  static Map<String, Object?>? mapaOpcional(Object? json) =>
      json == null ? null : mapa(json);

  static List<Object?> lista(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor is List) {
      return valor;
    }
    throw FormatException('Falta la lista $clave');
  }

  static String texto(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor is String) {
      return valor;
    }
    throw FormatException('Falta el texto $clave');
  }

  static String? textoOpcional(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor == null || valor is String) {
      return valor as String?;
    }
    throw FormatException('El campo $clave no es un texto');
  }

  static int entero(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor is int) {
      return valor;
    }
    throw FormatException('Falta el entero $clave');
  }

  static DateTime instante(Map<String, Object?> m, String clave) =>
      instanteOpcional(m, clave) ??
      (throw FormatException('Falta la fecha $clave'));

  static DateTime? instanteOpcional(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor == null) {
      return null;
    }
    if (valor is String) {
      return DateTime.parse(valor);
    }
    throw FormatException('La fecha $clave no es válida');
  }
}
