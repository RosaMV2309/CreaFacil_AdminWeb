import '../../catalogo/domain/precio.dart';

/// Versión de la configuración de precios (RF-08): costo de mano de obra
/// por hora y factores de complejidad. Los valores son decimales exactos
/// con 2 decimales (se guardan en céntimos con [Precio], nunca `double`).
class VersionPrecios {
  const VersionPrecios({
    required this.id,
    required this.costoManoObraHora,
    required this.factorBaja,
    required this.factorMedia,
    required this.factorAlta,
    required this.vigenteDesde,
    this.vigenteHasta,
    this.creadaPor,
  });

  final String id;
  final Precio costoManoObraHora;
  final Precio factorBaja;
  final Precio factorMedia;
  final Precio factorAlta;
  final DateTime vigenteDesde;

  /// `null` en la versión vigente.
  final DateTime? vigenteHasta;

  /// Nombre de quien la creó (puede faltar).
  final String? creadaPor;

  bool get esVigente => vigenteHasta == null;
}

/// Configuración vigente e historial (`GET /admin/configuracion-precios`).
class ConfiguracionPrecios {
  const ConfiguracionPrecios({required this.vigente, required this.historial});

  final VersionPrecios vigente;

  /// Versiones anteriores, de la más reciente a la más antigua.
  final List<VersionPrecios> historial;

  /// Vigente + historial, para la tabla de versiones.
  List<VersionPrecios> get versiones => [vigente, ...historial];
}

/// Respuesta del POST: `creada` es `false` (HTTP 200) si los valores eran
/// los mismos que los vigentes y no se creó ninguna versión.
class ResultadoGuardarPrecios {
  const ResultadoGuardarPrecios({
    required this.creada,
    required this.configuracion,
  });

  final bool creada;
  final ConfiguracionPrecios configuracion;
}

/// Datos del formulario de una versión nueva.
class DatosPrecios {
  const DatosPrecios({
    required this.costoManoObraHora,
    required this.factorBaja,
    required this.factorMedia,
    required this.factorAlta,
  });

  final Precio costoManoObraHora;
  final Precio factorBaja;
  final Precio factorMedia;
  final Precio factorAlta;

  /// Cuerpo del POST: los valores viajan como TEXTO (`"5.00"`).
  Map<String, Object?> aJson() => {
    'costoManoObraHora': costoManoObraHora.textoApi,
    'factores': {
      'BAJA': factorBaja.textoApi,
      'MEDIA': factorMedia.textoApi,
      'ALTA': factorAlta.textoApi,
    },
  };
}

/// Validaciones con los mismos límites que el servidor (subfase 3.1):
/// tarifa > 0 y ≤ 9999.99; factores entre 0.50 y 5.00; BAJA ≤ MEDIA ≤ ALTA.
/// Siempre con 2 decimales como máximo y punto decimal.
abstract final class ValidacionesPrecios {
  static const tarifaMaximaCentesimas = 999999;
  static const factorMinimoCentesimas = 50;
  static const factorMaximoCentesimas = 500;

  static const mensajeOrdenMedia =
      'El factor media no puede ser menor que el factor baja.';
  static const mensajeOrdenAlta =
      'El factor alta no puede ser menor que el factor media.';

  static final _numeroDecimal = RegExp(r'^\d+(\.\d+)?$');

  static String? _formato(String texto, String vacio) {
    if (texto.isEmpty) {
      return vacio;
    }
    if (texto.contains(',')) {
      return 'Usa el punto como separador decimal (por ejemplo, 1.25).';
    }
    if (!_numeroDecimal.hasMatch(texto)) {
      return 'Escribe un número válido, por ejemplo 1.25.';
    }
    if (!Precio.formatoApi.hasMatch(texto)) {
      return 'Admite como máximo 2 decimales.';
    }
    return null;
  }

  static String? tarifa(String? valor) {
    final texto = (valor ?? '').trim();
    final error = _formato(texto, 'Escribe el costo por hora.');
    if (error != null) {
      return error;
    }
    final numero = Precio.intentar(texto);
    if (numero == null || numero.centavos > tarifaMaximaCentesimas) {
      return 'El costo por hora no puede superar 9999.99.';
    }
    if (numero.centavos <= 0) {
      return 'El costo por hora debe ser mayor que 0.';
    }
    return null;
  }

  static String? factor(String? valor) {
    final texto = (valor ?? '').trim();
    final error = _formato(texto, 'Escribe el factor.');
    if (error != null) {
      return error;
    }
    final numero = Precio.intentar(texto);
    if (numero == null ||
        numero.centavos < factorMinimoCentesimas ||
        numero.centavos > factorMaximoCentesimas) {
      return 'El factor debe estar entre 0.50 y 5.00.';
    }
    return null;
  }

  /// Orden BAJA ≤ MEDIA ≤ ALTA (iguales permitidos). Devuelve el error de
  /// cada campo afectado (`MEDIA` o `ALTA`).
  static Map<String, String> orden(Precio baja, Precio media, Precio alta) => {
    if (baja > media) 'MEDIA': mensajeOrdenMedia,
    if (media > alta) 'ALTA': mensajeOrdenAlta,
  };
}

extension ComparacionPrecio on Precio {
  bool operator >(Precio otro) => compareTo(otro) > 0;
}

/// Contrato de `/admin/configuracion-precios` (Bearer ADMIN).
abstract interface class ConfiguracionPreciosRepository {
  /// `null` si todavía no hay una versión vigente (404 del servidor).
  Future<ConfiguracionPrecios?> obtener();

  /// Crea una versión nueva (201) o, si los valores son iguales, no crea
  /// nada (200 `creada: false`).
  Future<ResultadoGuardarPrecios> guardar(DatosPrecios datos);
}
