import '../../../core/network/red.dart';
import '../../catalogo/data/catalogo_repositories_impl.dart';
import '../../catalogo/domain/precio.dart';
import '../domain/configuracion_precios.dart';

/// Conversión del JSON de la configuración de precios (subfase 3.1).
abstract final class PreciosModelos {
  static VersionPrecios version(Object? json) {
    final m = _mapa(json);
    final f = _mapa(m['factores']);
    final creadaPor = m['creadaPor'];
    final hasta = m['vigenteHasta'];
    return VersionPrecios(
      id: _texto(m, 'id'),
      costoManoObraHora: Precio.desdeApi(m['costoManoObraHora']),
      factorBaja: Precio.desdeApi(f['BAJA']),
      factorMedia: Precio.desdeApi(f['MEDIA']),
      factorAlta: Precio.desdeApi(f['ALTA']),
      vigenteDesde: DateTime.parse(_texto(m, 'vigenteDesde')),
      vigenteHasta: hasta == null
          ? null
          : DateTime.parse(_texto(m, 'vigenteHasta')),
      creadaPor: creadaPor is Map && creadaPor['nombre'] is String
          ? creadaPor['nombre'] as String
          : null,
    );
  }

  static ConfiguracionPrecios configuracion(Object? json) {
    final m = _mapa(json);
    final historial = m['historial'];
    if (historial is! List) {
      throw const FormatException('Falta el historial');
    }
    return ConfiguracionPrecios(
      vigente: version(m['vigente']),
      historial: [for (final v in historial) version(v)],
    );
  }

  static Map<String, Object?> _mapa(Object? json) {
    if (json is Map) {
      return json.cast<String, Object?>();
    }
    throw const FormatException('Se esperaba un objeto JSON');
  }

  static String _texto(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor is String) {
      return valor;
    }
    throw FormatException('Falta el texto $clave');
  }
}

/// Configuración de precios contra `/admin/configuracion-precios` [RF-08].
///
/// - GET → 200 `{vigente, historial}`; 404 si no hay vigente.
/// - POST → 201 `{creada: true, …}` si algo cambia; 200 `{creada: false,
///   …}` si los valores son iguales; 400 VALIDACION por campo.
class ConfiguracionPreciosRepositoryImpl
    implements ConfiguracionPreciosRepository {
  ConfiguracionPreciosRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/admin/configuracion-precios';

  @override
  Future<ConfiguracionPrecios?> obtener() async {
    final Object? cuerpo;
    try {
      cuerpo = (await _api.get(ruta)).data;
    } on ApiException catch (error) {
      if (error.estadoHttp == 404 && error.codigo == 'NO_ENCONTRADO') {
        return null;
      }
      rethrow;
    }
    return _leer(() => PreciosModelos.configuracion(cuerpo));
  }

  @override
  Future<ResultadoGuardarPrecios> guardar(DatosPrecios datos) async {
    final r = await _api.post(ruta, datos: datos.aJson());
    return _leer(() {
      final cuerpo = r.data;
      final creada = cuerpo is Map ? cuerpo['creada'] : null;
      if (creada is! bool) {
        throw const FormatException('Falta creada');
      }
      return ResultadoGuardarPrecios(
        creada: creada,
        configuracion: PreciosModelos.configuracion(cuerpo),
      );
    });
  }

  T _leer<T>(T Function() conversion) {
    try {
      return conversion();
    } on FormatException {
      throw respuestaInvalidaCatalogo;
    }
  }
}
