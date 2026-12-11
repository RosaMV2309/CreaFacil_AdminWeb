import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../pedidos/domain/pedido.dart';

/// Solicitudes de los clientes [RF-10][RF-11][RF-21][RN-05].
///
/// El estado de una solicitud sigue al de su cotización
/// (`PENDIENTE → ENVIADA → ACEPTADA | RECHAZADA`), por eso usa
/// [EstadoCotizacion].

/// Origen de la cotización de una solicitud.
enum OrigenCotizacion {
  /// Cotización estimada que calculó el servidor desde la app.
  calculada('CALCULADA', 'Calculada'),

  /// Precio puesto por la administradora al responder (sin desglose).
  manual('MANUAL', 'Manual');

  const OrigenCotizacion(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static OrigenCotizacion? desdeApi(Object? valor) => valor == null
      ? null
      : values.firstWhere(
          (o) => o.api == valor,
          orElse: () => throw FormatException('Origen no válido: $valor'),
        );
}

/// Resumen de la cotización en la lista de solicitudes.
class CotizacionBreve {
  const CotizacionBreve({
    required this.id,
    required this.estado,
    required this.esEstimada,
    required this.valorEstimado,
    this.precioFinal,
  });

  final String id;
  final EstadoCotizacion estado;
  final bool esEstimada;
  final Precio valorEstimado;
  final Precio? precioFinal;

  /// Precio que se muestra: el confirmado o, si no hay, el estimado.
  Precio get valorMostrado => precioFinal ?? valorEstimado;
}

/// Imagen de referencia con un enlace TEMPORAL firmado por el servidor.
class ImagenSolicitud {
  const ImagenSolicitud({
    required this.id,
    required this.orden,
    this.url,
    this.caducaEn,
  });

  final String id;
  final int orden;

  /// `null` si el almacenamiento no pudo generar el enlace.
  final String? url;
  final DateTime? caducaEn;
}

/// Fila de `GET /admin/solicitudes`.
class SolicitudResumen {
  const SolicitudResumen({
    required this.id,
    required this.cliente,
    required this.descripcion,
    required this.fechaDeseada,
    required this.estado,
    required this.totalImagenes,
    required this.creadaEn,
    this.servicio,
    this.origen,
    this.cotizacion,
    this.pedido,
  });

  final String id;
  final ClienteContacto cliente;
  final ServicioVinculado? servicio;
  final String descripcion;
  final DateTime fechaDeseada;
  final EstadoCotizacion estado;
  final int totalImagenes;
  final OrigenCotizacion? origen;
  final DateTime creadaEn;
  final CotizacionBreve? cotizacion;
  final PedidoVinculado? pedido;

  String get nombreServicio => servicio?.nombre ?? 'Sin servicio';
}

/// Detalle `GET /admin/solicitudes/:id`.
class SolicitudDetalle extends SolicitudResumen {
  const SolicitudDetalle({
    required super.id,
    required super.cliente,
    required super.descripcion,
    required super.fechaDeseada,
    required super.estado,
    required super.totalImagenes,
    required super.creadaEn,
    required this.imagenes,
    super.servicio,
    super.origen,
    super.cotizacion,
    super.pedido,
    this.cotizacionDetalle,
  });

  final List<ImagenSolicitud> imagenes;

  /// Cotización completa con desglose, o `null` si aún no tiene.
  final CotizacionDetalle? cotizacionDetalle;

  /// RF-11: solo se responde con precio una solicitud sin cotización.
  bool get sePuedeResponder => cotizacionDetalle == null;

  /// RF-12: solicitud ACEPTADA con cotización y sin pedido.
  bool get sePuedeConvertir =>
      cotizacionDetalle?.sePuedeConvertir == true && pedido == null;

  /// Primer instante en que caduca algún enlace de imagen (o `null`).
  DateTime? get primeraCaducidad {
    DateTime? primera;
    for (final i in imagenes) {
      final c = i.caducaEn;
      if (c != null && (primera == null || c.isBefore(primera))) {
        primera = c;
      }
    }
    return primera;
  }
}

/// Cuerpo de `PATCH /admin/solicitudes/:id/responder` (complejidad por
/// defecto del servidor: MEDIA).
class DatosRespuesta {
  const DatosRespuesta({required this.precioFinal, this.observaciones});

  final Precio precioFinal;
  final String? observaciones;

  Map<String, Object?> aJson() => DatosEnvio(
    precioFinal: precioFinal,
    observaciones: observaciones,
  ).aJson();
}

/// Contrato de las solicitudes de la administradora.
abstract interface class SolicitudesRepository {
  Future<Paginado<SolicitudResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoCotizacion? estado,
  });

  Future<SolicitudDetalle> obtener(String id);

  /// 200 con el detalle; 409 si ya tiene cotización o no está pendiente;
  /// 400 por campo; 422 sin configuración de precios.
  Future<SolicitudDetalle> responder(String id, DatosRespuesta datos);
}
