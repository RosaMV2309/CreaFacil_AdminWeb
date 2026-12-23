/// Avisos de la administradora [RF-20]: pendientes que el servidor calcula al
/// consultar (comprobantes por revisar y solicitudes por responder). No se
/// guardan ni se marcan como leídos (Backend PR #26).
library;

/// Tipo de aviso que envía `GET /admin/notificaciones`.
enum TipoAviso {
  comprobantePorRevisar('COMPROBANTE_POR_REVISAR'),
  solicitudNueva('SOLICITUD_NUEVA'),

  /// Un tipo que esta versión del panel todavía no conoce.
  otro('');

  const TipoAviso(this.api);

  final String api;

  static TipoAviso desdeApi(Object? valor) =>
      values.firstWhere((t) => t != otro && t.api == valor, orElse: () => otro);
}

/// A qué pantalla lleva el aviso.
enum TipoDestinoAviso {
  pago('PAGO'),
  solicitud('SOLICITUD'),
  otro('');

  const TipoDestinoAviso(this.api);

  final String api;

  static TipoDestinoAviso desdeApi(Object? valor) =>
      values.firstWhere((t) => t != otro && t.api == valor, orElse: () => otro);
}

class DestinoAviso {
  const DestinoAviso({required this.tipo, required this.id});

  final TipoDestinoAviso tipo;
  final String id;
}

class Aviso {
  const Aviso({
    required this.tipo,
    required this.titulo,
    required this.mensaje,
    required this.creadaEn,
    required this.destino,
  });

  final TipoAviso tipo;
  final String titulo;
  final String mensaje;
  final DateTime creadaEn;
  final DestinoAviso? destino;
}

/// Respuesta de `GET /admin/notificaciones`. Los contadores los da el
/// servidor (la interfaz no cuenta). [disponible] es `false` si la API aún no
/// tiene la ruta (404): el panel sigue funcionando sin insignia.
class ResumenAvisos {
  const ResumenAvisos({
    required this.total,
    required this.comprobantesPorRevisar,
    required this.solicitudesPendientes,
    required this.avisos,
    this.disponible = true,
  });

  static const noDisponible = ResumenAvisos(
    total: 0,
    comprobantesPorRevisar: 0,
    solicitudesPendientes: 0,
    avisos: [],
    disponible: false,
  );

  final int total;
  final int comprobantesPorRevisar;
  final int solicitudesPendientes;
  final List<Aviso> avisos;
  final bool disponible;

  bool get vacio => total == 0 && avisos.isEmpty;

  /// Pendientes que no caben en la lista ([total] > avisos recibidos).
  int get restantes => total > avisos.length ? total - avisos.length : 0;
}

abstract interface class AvisosRepository {
  /// Hasta [limite] avisos (1 a 50), más antiguos o recientes según decida
  /// el servidor.
  Future<ResumenAvisos> obtener({int limite});
}
