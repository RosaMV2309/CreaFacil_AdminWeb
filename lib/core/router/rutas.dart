/// Rutas del panel administrativo (go_router).
abstract final class Rutas {
  /// Inicio (dashboard).
  static const inicio = '/';

  /// Catálogo: categorías, servicios y materiales (Fase 2).
  static const catalogo = '/catalogo';

  /// Precios, mano de obra y factor de complejidad (Fase 3).
  static const precios = '/precios';

  /// Cotizaciones (Fase 3).
  static const cotizaciones = '/cotizaciones';

  /// Detalle de una cotización: `/cotizaciones/<id>` (Fase 3).
  static String cotizacion(String id) => '$cotizaciones/$id';

  /// Solicitudes de los clientes (Fase 4).
  static const solicitudes = '/solicitudes';

  /// Detalle de una solicitud: `/solicitudes/<id>` (Fase 4).
  static String solicitud(String id) => '$solicitudes/$id';

  /// Pedidos (Fase 4).
  static const pedidos = '/pedidos';

  /// Detalle de un pedido: `/pedidos/<id>` (Fase 4).
  static String pedido(String id) => '$pedidos/$id';

  /// Pagos: bandeja de comprobantes y configuración (v1.1).
  static const pagos = '/pagos';

  /// Parámetro con el pago que abre un aviso.
  static const parametroPago = 'pago';

  /// «Pagos › Por revisar» abriendo el pago [id]: `/pagos?pago=<id>` (RF-20).
  static String pagoPorRevisar(String id) =>
      Uri(path: pagos, queryParameters: {parametroPago: id}).toString();

  /// Agenda (Fase 5).
  static const agenda = '/agenda';

  /// Reportes (Fase 7).
  static const reportes = '/reportes';

  /// Inicio de sesión de la administradora (RF-01 y RF-02). Fuera del
  /// AdminShell y sin protección.
  static const acceso = '/acceso';

  /// Catálogo de componentes Cf*. Solo existe en modo debug.
  static const componentes = '/dev/componentes';

  /// Parámetro de consulta con el destino al que volver tras iniciar sesión.
  static const parametroDesde = 'desde';

  /// `/acceso?desde=<destino>` (o `/acceso` si no hay destino).
  static String accesoDesde(String? destino) => destino == null
      ? acceso
      : Uri(
          path: acceso,
          queryParameters: {parametroDesde: destino},
        ).toString();
}
