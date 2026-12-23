import '../../../core/datos/lector_json.dart';
import '../../../core/network/red.dart';
import '../../pedidos/data/pedidos_repository_impl.dart';
import '../domain/avisos.dart';

/// Conversión del JSON de `GET /admin/notificaciones` (Backend PR #26).
abstract final class AvisosModelos {
  static Aviso aviso(Object? json) {
    final m = LectorJson.mapa(json);
    final destino = LectorJson.mapaOpcional(m['destino']);
    return Aviso(
      tipo: TipoAviso.desdeApi(m['tipo']),
      titulo: LectorJson.texto(m, 'titulo'),
      mensaje: LectorJson.texto(m, 'mensaje'),
      creadaEn: LectorJson.instante(m, 'creadaEn'),
      destino: destino == null
          ? null
          : DestinoAviso(
              tipo: TipoDestinoAviso.desdeApi(destino['tipo']),
              id: LectorJson.texto(destino, 'id'),
            ),
    );
  }

  static ResumenAvisos resumen(Object? json) {
    final m = LectorJson.mapa(json);
    return ResumenAvisos(
      total: LectorJson.entero(m, 'total'),
      comprobantesPorRevisar: LectorJson.entero(m, 'comprobantesPorRevisar'),
      solicitudesPendientes: LectorJson.entero(m, 'solicitudesPendientes'),
      avisos: [for (final a in LectorJson.lista(m, 'datos')) aviso(a)],
    );
  }
}

/// Avisos contra `/admin/notificaciones` (Bearer de ADMIN).
class AvisosRepositoryImpl implements AvisosRepository {
  AvisosRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/admin/notificaciones';
  static const limitePorDefecto = 20;

  @override
  Future<ResumenAvisos> obtener({int limite = limitePorDefecto}) async {
    final r = await _api.get(ruta, consulta: {'limite': '$limite'});
    return leerRespuesta(() => AvisosModelos.resumen(r.data));
  }
}
