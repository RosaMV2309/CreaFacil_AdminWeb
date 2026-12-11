import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Reloj de la app. Se sustituye en las pruebas para fijar «hoy» y la
/// caducidad de los enlaces de las imágenes.
final relojProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Días del calendario tal como los usa la API (`AAAA-MM-DD`, sin hora).
///
/// Solo convierte y da formato: las reglas de fechas (mínimos, máximos,
/// duración por defecto) las aplica el servidor.
abstract final class Dia {
  static final _api = DateFormat('yyyy-MM-dd');
  static final _local = DateFormat('dd/MM/yyyy');
  static final _formatoApi = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _formatoLocal = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$');

  /// Solo el día (00:00 local) de [fecha].
  static DateTime de(DateTime fecha) =>
      DateTime(fecha.year, fecha.month, fecha.day);

  /// «2027-01-15» → día. [FormatException] si no tiene ese formato.
  static DateTime desdeApi(Object? valor) {
    if (valor is String && _formatoApi.hasMatch(valor)) {
      final p = valor.split('-').map(int.parse).toList();
      final dia = DateTime(p[0], p[1], p[2]);
      if (dia.month == p[1] && dia.day == p[2]) {
        return dia;
      }
    }
    throw FormatException('Fecha no válida: $valor');
  }

  /// Día → «2027-01-15».
  static String aApi(DateTime dia) => _api.format(dia);

  /// Día → «15/01/2027».
  static String formato(DateTime dia) => _local.format(dia);

  /// «15/01/2027» escrito por la usuaria → día; `null` si no es una fecha
  /// real del calendario.
  static DateTime? leer(String texto) {
    final m = _formatoLocal.firstMatch(texto.trim());
    if (m == null) {
      return null;
    }
    final d = int.parse(m.group(1)!);
    final mes = int.parse(m.group(2)!);
    final a = int.parse(m.group(3)!);
    final dia = DateTime(a, mes, d);
    return dia.month == mes && dia.day == d ? dia : null;
  }
}
