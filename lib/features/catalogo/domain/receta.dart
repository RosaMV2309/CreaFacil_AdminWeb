import 'precio.dart';
import 'servicios.dart';

/// Receta de un servicio (RF-08): horas de mano de obra por unidad y la
/// cantidad de referencia de cada material habitual.
///
/// El panel **no** calcula precios: solo guarda la receta y muestra el
/// estimado que devuelve el servidor (`POST /cotizaciones/calcular`).
class DatosReceta {
  const DatosReceta({required this.horas, required this.cantidades});

  /// Horas por unidad; `null` = sin horas (el servicio no es cotizable).
  final Precio? horas;

  /// Cantidad de referencia por id de material; `null` = sin cantidad.
  final Map<String, Precio?> cantidades;

  /// Cuerpo del `PATCH /admin/servicios/:id`: SOLO horas y cantidades, con
  /// los MISMOS materiales que ya tiene el servicio y en el mismo orden.
  Map<String, Object?> aJson(ServicioDetalle servicio) => {
    'horasManoObraReferencia': horas?.textoApi,
    'materiales': [
      for (final m in servicio.materiales)
        {'materialId': m.id, 'cantidadReferencial': cantidades[m.id]?.textoApi},
    ],
  };

  /// `true` si no cambia nada respecto a la receta guardada.
  bool igualA(ServicioDetalle servicio) =>
      horas == servicio.horasManoObraReferencia &&
      servicio.materiales.every(
        (m) => cantidades[m.id] == m.cantidadReferencial,
      );
}

/// Validaciones de la receta con los mismos límites que el servidor
/// (subfase 3.1). El servidor vuelve a validar siempre.
abstract final class ValidacionesReceta {
  /// 999.99 horas como máximo.
  static const horasMaximasCentesimas = 99999;

  /// 99999.99 como máximo por material.
  static const cantidadMaximaCentesimas = 9999999;

  static final _numeroDecimal = RegExp(r'^\d+(\.\d+)?$');

  /// Horas opcionales: vacío = sin horas.
  static String? horas(String? valor) => _decimalOpcional(
    valor,
    sujeto: 'Las horas',
    maximo: horasMaximasCentesimas,
    textoMaximo: '999.99',
  );

  /// Cantidad opcional: vacío = sin cantidad.
  static String? cantidad(String? valor) => _decimalOpcional(
    valor,
    sujeto: 'La cantidad',
    maximo: cantidadMaximaCentesimas,
    textoMaximo: '99999.99',
  );

  /// Texto ya validado → valor (o `null` si está vacío).
  static Precio? leer(String texto) =>
      texto.trim().isEmpty ? null : Precio.intentar(texto);

  static String? _decimalOpcional(
    String? valor, {
    required String sujeto,
    required int maximo,
    required String textoMaximo,
  }) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) {
      return null;
    }
    if (texto.contains(',')) {
      return 'Usa el punto como separador decimal (por ejemplo, 1.50).';
    }
    if (!_numeroDecimal.hasMatch(texto)) {
      return 'Escribe un número válido, por ejemplo 1.50.';
    }
    if (!Precio.formatoApi.hasMatch(texto)) {
      return '$sujeto admite como máximo 2 decimales.';
    }
    final numero = Precio.intentar(texto);
    if (numero == null || numero.centavos > maximo) {
      return '$sujeto no puede superar $textoMaximo.';
    }
    if (numero.centavos <= 0) {
      return '$sujeto debe ser mayor que 0 (o déjalo vacío).';
    }
    return null;
  }
}

/// Nivel de complejidad del cálculo del servidor.
enum Complejidad {
  baja('BAJA', 'Baja'),
  media('MEDIA', 'Media'),
  alta('ALTA', 'Alta');

  const Complejidad(this.api, this.etiqueta);

  /// Valor que espera la API.
  final String api;

  /// Texto para la interfaz.
  final String etiqueta;
}

/// Margen del aviso informativo: 25 % del precio «Desde».
const margenAvisoDesdePorcentaje = 25;

/// Función pura del aviso de la receta: `true` si el estimado del servidor
/// en BAJA se aleja MÁS de un 25 % del precio «Desde» (por arriba o por
/// abajo). Sin «Desde» no hay aviso. Compara en centésimas (enteros), sin
/// `double`. El aviso es solo informativo: nunca bloquea el guardado.
bool estimadoAlejadoDelDesde({
  required Precio estimadoBaja,
  required Precio? desde,
}) {
  if (desde == null || desde.centavos <= 0) {
    return false;
  }
  final diferencia = (estimadoBaja.centavos - desde.centavos).abs();
  return diferencia * 100 > desde.centavos * margenAvisoDesdePorcentaje;
}

/// Cálculo del estimado en el servidor (`POST /cotizaciones/calcular`).
///
/// Errores (como `ApiException`): 422 «Este servicio se cotiza por
/// WhatsApp.», 429 por el límite de cálculos por minuto, 404 si el servicio
/// no está disponible.
abstract interface class EstimadorRepository {
  Future<Precio> calcular(String servicioId, Complejidad complejidad);
}
