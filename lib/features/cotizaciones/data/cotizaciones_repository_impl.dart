import '../../../core/network/red.dart';
import '../../catalogo/data/catalogo_modelos.dart';
import '../../catalogo/data/catalogo_repositories_impl.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../domain/cotizacion.dart';

/// Conversión del JSON de las cotizaciones de la administradora (3.2).
abstract final class CotizacionesModelos {
  static CotizacionResumen resumen(Object? json) {
    final m = _mapa(json);
    return CotizacionResumen(
      id: _texto(m, 'id'),
      cliente: _cliente(m['cliente']),
      servicioId: _texto(_mapa(m['servicio']), 'id'),
      servicioNombre: _texto(_mapa(m['servicio']), 'nombre'),
      complejidad: complejidadDesdeApi(m['complejidad']),
      cantidad: _entero(m, 'cantidad'),
      estado: EstadoCotizacion.desdeApi(m['estado']),
      esEstimada: _booleano(m, 'esEstimada'),
      valorEstimado: Precio.desdeApi(m['valorEstimado']),
      precioFinal: _precioOpcional(m['precioFinal']),
      creadaEn: _fecha(m['creadaEn'])!,
      enviadaEn: _fecha(m['enviadaEn']),
      respondidaEn: _fecha(m['respondidaEn']),
      pedido: PedidoVinculado.desdeJson(m['pedido']),
    );
  }

  static CotizacionDetalle detalle(Object? json) {
    final m = _mapa(json);
    final r = resumen(m);
    final d = _mapa(m['desglose']);
    final materiales = d['materiales'];
    if (materiales is! List) {
      throw const FormatException('Faltan los materiales del desglose');
    }
    final version = _mapa(d['configuracionPrecios']);
    return CotizacionDetalle(
      id: r.id,
      cliente: r.cliente,
      servicioId: r.servicioId,
      servicioNombre: r.servicioNombre,
      complejidad: r.complejidad,
      cantidad: r.cantidad,
      estado: r.estado,
      esEstimada: r.esEstimada,
      valorEstimado: r.valorEstimado,
      precioFinal: r.precioFinal,
      creadaEn: r.creadaEn,
      enviadaEn: r.enviadaEn,
      respondidaEn: r.respondidaEn,
      pedido: r.pedido,
      anchoCm: _textoOpcional(m['anchoCm']),
      altoCm: _textoOpcional(m['altoCm']),
      detallesDiseno: _texto(m, 'detallesDiseno'),
      observacionesAdmin: _textoOpcional(m['observacionesAdmin']),
      desglose: DesgloseCotizacion(
        materiales: [for (final l in materiales) _linea(l)],
        subtotalMateriales: Precio.desdeApi(d['subtotalMateriales']),
        horasManoObra: _texto(d, 'horasManoObra'),
        costoManoObraHora: Precio.desdeApi(d['costoManoObraHora']),
        costoManoObra: Precio.desdeApi(d['costoManoObra']),
        factorComplejidad: _texto(d, 'factorComplejidad'),
        valorEstimado: Precio.desdeApi(d['valorEstimado']),
        configuracionPreciosId: _texto(version, 'id'),
        vigenteDesde: _fecha(version['vigenteDesde'])!,
      ),
    );
  }

  static LineaMaterialCotizada _linea(Object? json) {
    final m = _mapa(json);
    return LineaMaterialCotizada(
      materialId: _texto(m, 'materialId'),
      nombre: _texto(m, 'nombre'),
      unidad: _texto(m, 'unidad'),
      cantidad: _texto(m, 'cantidad'),
      precioUnitario: Precio.desdeApi(m['precioUnitario']),
      subtotal: Precio.desdeApi(m['subtotal']),
    );
  }

  static ClienteCotizacion _cliente(Object? json) {
    final m = _mapa(json);
    return ClienteCotizacion(
      id: _texto(m, 'id'),
      nombre: _texto(m, 'nombre'),
      email: _texto(m, 'email'),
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

  static String? _textoOpcional(Object? valor) =>
      valor == null ? null : (valor is String ? valor : throw _formato);

  static int _entero(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor is int) {
      return valor;
    }
    throw FormatException('Falta el entero $clave');
  }

  static bool _booleano(Map<String, Object?> m, String clave) {
    final valor = m[clave];
    if (valor is bool) {
      return valor;
    }
    throw FormatException('Falta el booleano $clave');
  }

  static Precio? _precioOpcional(Object? valor) =>
      valor == null ? null : Precio.desdeApi(valor);

  static DateTime? _fecha(Object? valor) {
    if (valor == null) {
      return null;
    }
    if (valor is String) {
      return DateTime.parse(valor);
    }
    throw _formato;
  }

  static const _formato = FormatException('Valor no válido');
}

/// Cotizaciones contra `/admin/cotizaciones` (Bearer de ADMIN)
/// [RF-09][RF-11].
///
/// - GET `?pagina&porPagina&estado` → `{datos, paginacion}`.
/// - GET `/:id` → detalle con desglose; 404 «La cotización no existe.».
/// - PATCH `/:id/enviar` `{precioFinal, observacionesAdmin?}` → 200 con el
///   detalle; 409 si ya no está PENDIENTE; 400 VALIDACION por campo.
class CotizacionesRepositoryImpl implements CotizacionesRepository {
  CotizacionesRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/admin/cotizaciones';

  @override
  Future<Paginado<CotizacionResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoCotizacion? estado,
  }) async {
    final r = await _api.get(
      ruta,
      consulta: {
        'pagina': pagina,
        'porPagina': porPagina,
        'estado': ?estado?.api,
      },
    );
    return _leer(
      () => CatalogoModelos.paginado(r.data, CotizacionesModelos.resumen),
    );
  }

  @override
  Future<CotizacionDetalle> obtener(String id) async {
    final r = await _api.get('$ruta/$id');
    return _leer(() => CotizacionesModelos.detalle(r.data));
  }

  @override
  Future<CotizacionDetalle> enviar(String id, DatosEnvio datos) async {
    final r = await _api.patch('$ruta/$id/enviar', datos: datos.aJson());
    return _leer(() => CotizacionesModelos.detalle(r.data));
  }

  T _leer<T>(T Function() conversion) {
    try {
      return conversion();
    } on FormatException {
      throw respuestaInvalidaCatalogo;
    }
  }
}
