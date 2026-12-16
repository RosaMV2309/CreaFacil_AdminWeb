import '../../../core/datos/lector_json.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../agenda/data/agenda_repository_impl.dart';
import '../../catalogo/data/catalogo_modelos.dart';
import '../../catalogo/data/catalogo_repositories_impl.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../cotizaciones/data/cotizaciones_repository_impl.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../pagos/data/pagos_repository_impl.dart';
import '../domain/pedido.dart';

/// Conversión del JSON de los pedidos (4.2).
abstract final class PedidosModelos {
  static ClienteContacto cliente(Object? json) {
    final m = LectorJson.mapa(json);
    return ClienteContacto(
      id: LectorJson.texto(m, 'id'),
      nombre: LectorJson.texto(m, 'nombre'),
      email: LectorJson.texto(m, 'email'),
      telefono: LectorJson.textoOpcional(m, 'telefono'),
    );
  }

  static ServicioVinculado? servicio(Object? json) {
    final m = LectorJson.mapaOpcional(json);
    return m == null
        ? null
        : ServicioVinculado(
            id: LectorJson.texto(m, 'id'),
            nombre: LectorJson.texto(m, 'nombre'),
          );
  }

  static PedidoResumen resumen(Object? json) => detalle(json, completo: false);

  static PedidoDetalle detalle(Object? json, {bool completo = true}) {
    final m = LectorJson.mapa(json);
    final solicitud = completo ? LectorJson.mapaOpcional(m['solicitud']) : null;
    final pagos = m['pagos'];
    final avisos = m['avisoPagos'];
    return PedidoDetalle(
      id: LectorJson.texto(m, 'id'),
      estado: EstadoPedido.desdeApi(m['estado']),
      cliente: cliente(m['cliente']),
      servicio: servicio(m['servicio']),
      precioAcordado: Precio.desdeApi(m['precioAcordado']),
      fechaInicio: Dia.desdeApi(m['fechaInicio']),
      fechaEntregaPrevista: Dia.desdeApi(m['fechaEntregaPrevista']),
      duracionEstimadaDias: LectorJson.entero(m, 'duracionEstimadaDias'),
      cotizacionId: LectorJson.textoOpcional(m, 'cotizacionId'),
      solicitudId: LectorJson.textoOpcional(m, 'solicitudId'),
      entregadoEn: LectorJson.instanteOpcional(m, 'entregadoEn'),
      creadoEn: LectorJson.instante(m, 'creadoEn'),
      actualizadoEn: LectorJson.instante(m, 'actualizadoEn'),
      pagos: pagos == null ? null : PagosModelos.resumen(pagos),
      ocupaAgenda: m['ocupaAgenda'] == true,
      anticipoVenceEn: LectorJson.instanteOpcional(m, 'anticipoVenceEn'),
      anticipoVencido: m['anticipoVencido'] == true,
      avisoPagos: avisos is List ? [for (final a in avisos) '$a'] : const [],
      avisoAgenda: AgendaModelos.avisoOpcional(m['avisoAgenda']),
      notas: completo ? LectorJson.textoOpcional(m, 'notas') : null,
      historial: completo
          ? [for (final c in LectorJson.lista(m, 'historial')) _cambio(c)]
          : const [],
      cotizacion: completo && m['cotizacion'] != null
          ? CotizacionesModelos.detalle(m['cotizacion'])
          : null,
      solicitud: solicitud == null
          ? null
          : SolicitudDelPedido(
              id: LectorJson.texto(solicitud, 'id'),
              descripcion: LectorJson.texto(solicitud, 'descripcion'),
              fechaDeseada: Dia.desdeApi(solicitud['fechaDeseada']),
              estado: EstadoCotizacion.desdeApi(solicitud['estado']),
              totalImagenes: LectorJson.entero(solicitud, 'totalImagenes'),
            ),
    );
  }

  static CambioPedido _cambio(Object? json) {
    final m = LectorJson.mapa(json);
    final anterior = m['estadoAnterior'];
    return CambioPedido(
      id: LectorJson.texto(m, 'id'),
      estadoAnterior: anterior == null ? null : EstadoPedido.desdeApi(anterior),
      estadoNuevo: EstadoPedido.desdeApi(m['estadoNuevo']),
      comentario: LectorJson.textoOpcional(m, 'comentario'),
      fecha: LectorJson.instante(m, 'fecha'),
      usuario: LectorJson.texto(LectorJson.mapa(m['usuario']), 'nombre'),
    );
  }
}

/// Pedidos contra `/admin/pedidos` (Bearer de ADMIN) [RF-12][RF-13].
class PedidosRepositoryImpl implements PedidosRepository {
  PedidosRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/admin/pedidos';

  @override
  Future<Paginado<PedidoResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoPedido? estado,
    DateTime? entregaDesde,
    DateTime? entregaHasta,
  }) async {
    final r = await _api.get(
      ruta,
      consulta: {
        'pagina': pagina,
        'porPagina': porPagina,
        'estado': ?estado?.api,
        if (entregaDesde != null) 'entregaDesde': Dia.aApi(entregaDesde),
        if (entregaHasta != null) 'entregaHasta': Dia.aApi(entregaHasta),
      },
    );
    return _leer(
      () => CatalogoModelos.paginado(r.data, PedidosModelos.resumen),
    );
  }

  @override
  Future<PedidoDetalle> obtener(String id) async {
    final r = await _api.get('$ruta/$id');
    return _leer(() => PedidosModelos.detalle(r.data));
  }

  @override
  Future<PedidoDetalle> crear(DatosNuevoPedido datos) async {
    final r = await _api.post(ruta, datos: datos.aJson());
    return _leer(() => PedidosModelos.detalle(r.data));
  }

  @override
  Future<PedidoDetalle> cambiarEstado(
    String id,
    DatosCambioEstado datos,
  ) async {
    final r = await _api.patch('$ruta/$id/estado', datos: datos.aJson());
    return _leer(() => PedidosModelos.detalle(r.data));
  }

  @override
  Future<PedidoDetalle> editar(String id, DatosEdicionPedido datos) async {
    final r = await _api.patch('$ruta/$id', datos: datos.aJson());
    return _leer(() => PedidosModelos.detalle(r.data));
  }
}

/// Convierte un JSON inesperado en un error claro para la interfaz.
T leerRespuesta<T>(T Function() conversion) {
  try {
    return conversion();
  } on FormatException {
    throw respuestaInvalidaCatalogo;
  }
}

T _leer<T>(T Function() conversion) => leerRespuesta(conversion);
