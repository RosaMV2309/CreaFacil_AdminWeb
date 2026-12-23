import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/avisos/domain/avisos.dart';
import 'package:creafacil_admin/features/avisos/presentation/avisos_providers.dart';
import 'package:flutter_riverpod/misc.dart';

/// Aviso de prueba como lo devolvería el servidor (Backend PR #26).
Aviso avisoPrueba({
  TipoAviso tipo = TipoAviso.comprobantePorRevisar,
  String id = 'g1',
  String? titulo,
  String mensaje = 'Ana Cliente envió un comprobante de \$ 19,32.',
}) => Aviso(
  tipo: tipo,
  titulo:
      titulo ??
      (tipo == TipoAviso.solicitudNueva
          ? 'Solicitud por responder'
          : 'Comprobante por revisar'),
  mensaje: mensaje,
  creadaEn: DateTime.utc(2026, 12, 22, 15, 30),
  destino: DestinoAviso(
    tipo: tipo == TipoAviso.solicitudNueva
        ? TipoDestinoAviso.solicitud
        : TipoDestinoAviso.pago,
    id: id,
  ),
);

ResumenAvisos resumenAvisos(List<Aviso> avisos, {int? total}) => ResumenAvisos(
  total: total ?? avisos.length,
  comprobantesPorRevisar: avisos
      .where((a) => a.tipo == TipoAviso.comprobantePorRevisar)
      .length,
  solicitudesPendientes: avisos
      .where((a) => a.tipo == TipoAviso.solicitudNueva)
      .length,
  avisos: avisos,
);

/// Repositorio en memoria que imita a `/admin/notificaciones`.
class RepositorioAvisosFalso implements AvisosRepository {
  RepositorioAvisosFalso([ResumenAvisos? resumen])
    : resumen = resumen ?? resumenAvisos(const []);

  ResumenAvisos resumen;
  ApiException? error;

  /// Si se indica, la respuesta espera a que termine (estado de carga).
  Future<void>? espera;
  int llamadas = 0;

  @override
  Future<ResumenAvisos> obtener({int limite = 20}) async {
    llamadas++;
    if (espera != null) await espera;
    if (error != null) throw error!;
    return resumen;
  }
}

List<Override> avisosSimulados([RepositorioAvisosFalso? repo]) => [
  avisosRepositoryProvider.overrideWithValue(repo ?? RepositorioAvisosFalso()),
];
