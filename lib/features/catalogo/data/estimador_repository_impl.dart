import '../../../core/network/red.dart';
import '../domain/precio.dart';
import '../domain/receta.dart';
import 'catalogo_repositories_impl.dart';

/// Estimado del servidor para 1 unidad (`POST /cotizaciones/calcular`)
/// [RF-07][RF-08]. El precio SIEMPRE lo calcula el servidor; aquí solo se
/// lee `valorEstimado` (texto con 2 decimales).
class EstimadorRepositoryImpl implements EstimadorRepository {
  EstimadorRepositoryImpl(this._api);

  final ApiClient _api;

  static const ruta = '/cotizaciones/calcular';

  @override
  Future<Precio> calcular(String servicioId, Complejidad complejidad) async {
    final r = await _api.post(
      ruta,
      datos: {
        'servicioId': servicioId,
        'complejidad': complejidad.api,
        'cantidad': 1,
      },
    );
    final cuerpo = r.data;
    try {
      if (cuerpo is! Map) {
        throw const FormatException('Se esperaba un objeto JSON');
      }
      return Precio.desdeApi(cuerpo['valorEstimado']);
    } on FormatException {
      throw respuestaInvalidaCatalogo;
    }
  }
}
