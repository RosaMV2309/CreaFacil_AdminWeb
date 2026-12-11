import '../../../core/datos/lector_json.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../catalogo/data/catalogo_modelos.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../cotizaciones/data/cotizaciones_repository_impl.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../pedidos/data/pedidos_repository_impl.dart';
import '../domain/solicitud.dart';

/// Conversión del JSON de las solicitudes (4.1).
abstract final class SolicitudesModelos {
  static SolicitudResumen resumen(Object? json) {
    final m = LectorJson.mapa(json);
    final c = LectorJson.mapaOpcional(m['cotizacion']);
    return _armar(
      m,
      cotizacion: c == null
          ? null
          : CotizacionBreve(
              id: LectorJson.texto(c, 'id'),
              estado: EstadoCotizacion.desdeApi(c['estado']),
              esEstimada: c['esEstimada'] == true,
              valorEstimado: Precio.desdeApi(c['valorEstimado']),
              precioFinal: c['precioFinal'] == null
                  ? null
                  : Precio.desdeApi(c['precioFinal']),
            ),
    );
  }

  static SolicitudDetalle detalle(Object? json) {
    final m = LectorJson.mapa(json);
    final c = m['cotizacion'] == null
        ? null
        : CotizacionesModelos.detalle(m['cotizacion']);
    return _armar(
      m,
      cotizacionDetalle: c,
      imagenes: [for (final i in LectorJson.lista(m, 'imagenes')) _imagen(i)]
        ..sort((a, b) => a.orden.compareTo(b.orden)),
      cotizacion: c == null
          ? null
          : CotizacionBreve(
              id: c.id,
              estado: c.estado,
              esEstimada: c.esEstimada,
              valorEstimado: c.valorEstimado,
              precioFinal: c.precioFinal,
            ),
    );
  }

  static SolicitudDetalle _armar(
    Map<String, Object?> m, {
    CotizacionBreve? cotizacion,
    CotizacionDetalle? cotizacionDetalle,
    List<ImagenSolicitud> imagenes = const [],
  }) => SolicitudDetalle(
    id: LectorJson.texto(m, 'id'),
    cliente: PedidosModelos.cliente(m['cliente']),
    servicio: PedidosModelos.servicio(m['servicio']),
    descripcion: LectorJson.texto(m, 'descripcion'),
    fechaDeseada: Dia.desdeApi(m['fechaDeseada']),
    estado: EstadoCotizacion.desdeApi(m['estado']),
    totalImagenes: LectorJson.entero(m, 'totalImagenes'),
    origen: OrigenCotizacion.desdeApi(m['origenCotizacion']),
    creadaEn: LectorJson.instante(m, 'creadaEn'),
    pedido: PedidoVinculado.desdeJson(m['pedido']),
    cotizacion: cotizacion,
    cotizacionDetalle: cotizacionDetalle,
    imagenes: imagenes,
  );

  static ImagenSolicitud _imagen(Object? json) {
    final m = LectorJson.mapa(json);
    return ImagenSolicitud(
      id: LectorJson.texto(m, 'id'),
      orden: LectorJson.entero(m, 'orden'),
      url: LectorJson.textoOpcional(m, 'url'),
      caducaEn: LectorJson.instanteOpcional(m, 'caducaEn'),
    );
  }
}

/// Solicitudes contra `/admin/solicitudes` (Bearer de ADMIN)
/// [RF-21][RF-11].
class SolicitudesRepositoryImpl implements SolicitudesRepository {
  SolicitudesRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/admin/solicitudes';

  @override
  Future<Paginado<SolicitudResumen>> listar({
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
    return leerRespuesta(
      () => CatalogoModelos.paginado(r.data, SolicitudesModelos.resumen),
    );
  }

  @override
  Future<SolicitudDetalle> obtener(String id) async {
    final r = await _api.get('$ruta/$id');
    return leerRespuesta(() => SolicitudesModelos.detalle(r.data));
  }

  @override
  Future<SolicitudDetalle> responder(String id, DatosRespuesta datos) async {
    final r = await _api.patch('$ruta/$id/responder', datos: datos.aJson());
    return leerRespuesta(() => SolicitudesModelos.detalle(r.data));
  }
}
