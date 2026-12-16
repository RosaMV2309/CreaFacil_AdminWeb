import '../../../core/fechas/dia.dart';
import '../../agenda/domain/agenda.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../pagos/domain/resumen_pagos.dart';
import 'estado_pedido.dart';

export 'estado_pedido.dart';

/// Pedidos de la administradora [RF-12][RF-13][RF-14][RN-02][RN-05].
///
/// El panel no calcula nada: el precio acordado, la duración por defecto y
/// las transiciones válidas las decide el servidor.

/// Cliente del pedido o de la solicitud (con teléfono para WhatsApp).
class ClienteContacto {
  const ClienteContacto({
    required this.id,
    required this.nombre,
    required this.email,
    this.telefono,
  });

  final String id;
  final String nombre;
  final String email;
  final String? telefono;
}

/// Servicio del catálogo `{id, nombre}`.
class ServicioVinculado {
  const ServicioVinculado({required this.id, required this.nombre});

  final String id;
  final String nombre;
}

/// Fila de `GET /admin/pedidos`.
class PedidoResumen {
  const PedidoResumen({
    required this.id,
    required this.estado,
    required this.cliente,
    required this.precioAcordado,
    required this.fechaInicio,
    required this.fechaEntregaPrevista,
    required this.duracionEstimadaDias,
    required this.creadoEn,
    required this.actualizadoEn,
    this.servicio,
    this.cotizacionId,
    this.solicitudId,
    this.entregadoEn,
    this.pagos,
    this.ocupaAgenda = false,
    this.anticipoVenceEn,
    this.anticipoVencido = false,
  });

  final String id;
  final EstadoPedido estado;
  final ClienteContacto cliente;
  final ServicioVinculado? servicio;

  /// RN-02: copia guardada al crear el pedido; nunca se edita.
  final Precio precioAcordado;
  final DateTime fechaInicio;
  final DateTime fechaEntregaPrevista;
  final int duracionEstimadaDias;
  final String? cotizacionId;
  final String? solicitudId;
  final DateTime? entregadoEn;
  final DateTime creadoEn;
  final DateTime actualizadoEn;

  /// Pagos (v1.1): montos exactos del servidor (`null` si la API aún no
  /// los envía).
  final ResumenPagos? pagos;

  /// RN-06 (propuesta): ocupa la agenda con el anticipo confirmado.
  final bool ocupaAgenda;
  final DateTime? anticipoVenceEn;

  /// Solo informativo: no cancela nada.
  final bool anticipoVencido;

  String get nombreServicio => servicio?.nombre ?? 'Sin servicio';
}

/// Cambio de estado del historial (quién, cuándo y comentario visible al
/// cliente).
class CambioPedido {
  const CambioPedido({
    required this.id,
    required this.estadoNuevo,
    required this.fecha,
    required this.usuario,
    this.estadoAnterior,
    this.comentario,
  });

  final String id;
  final EstadoPedido? estadoAnterior;
  final EstadoPedido estadoNuevo;
  final String? comentario;
  final DateTime fecha;

  /// Nombre de quien hizo el cambio.
  final String usuario;
}

/// Solicitud enlazada al pedido.
class SolicitudDelPedido {
  const SolicitudDelPedido({
    required this.id,
    required this.descripcion,
    required this.fechaDeseada,
    required this.estado,
    required this.totalImagenes,
  });

  final String id;
  final String descripcion;
  final DateTime fechaDeseada;
  final EstadoCotizacion estado;
  final int totalImagenes;
}

/// Detalle `GET /admin/pedidos/:id`.
class PedidoDetalle extends PedidoResumen {
  const PedidoDetalle({
    required super.id,
    required super.estado,
    required super.cliente,
    required super.precioAcordado,
    required super.fechaInicio,
    required super.fechaEntregaPrevista,
    required super.duracionEstimadaDias,
    required super.creadoEn,
    required super.actualizadoEn,
    required this.historial,
    super.servicio,
    super.cotizacionId,
    super.solicitudId,
    super.entregadoEn,
    super.pagos,
    super.ocupaAgenda,
    super.anticipoVenceEn,
    super.anticipoVencido,
    this.notas,
    this.cotizacion,
    this.solicitud,
    this.avisoPagos = const [],
    this.avisoAgenda,
  });

  /// Notas internas (el cliente no las ve).
  final String? notas;
  final List<CambioPedido> historial;
  final CotizacionDetalle? cotizacion;
  final SolicitudDelPedido? solicitud;

  /// Solo en la respuesta del cambio a ENTREGADO: avisos informativos de
  /// pagos (no bloquean, como RN-04).
  final List<String> avisoPagos;

  /// Solo al crear o editar: cruces de agenda calculados por el servidor
  /// antes de guardar. Informativo, no bloquea (RN-04).
  final AvisoAgenda? avisoAgenda;
}

/// Cuerpo de `POST /admin/pedidos` [RF-12].
class DatosNuevoPedido {
  const DatosNuevoPedido({
    required this.cotizacionId,
    required this.fechaInicio,
    required this.fechaEntregaPrevista,
    this.duracionEstimadaDias,
    this.notas,
    this.comentario,
  });

  final String cotizacionId;
  final DateTime fechaInicio;
  final DateTime fechaEntregaPrevista;

  /// Sin duración, el servidor usa los días entre inicio y entrega.
  final int? duracionEstimadaDias;
  final String? notas;
  final String? comentario;

  /// Nunca incluye el precio (RN-02: lo fija el servidor).
  Map<String, Object?> aJson() {
    final n = notas?.trim() ?? '';
    final c = comentario?.trim() ?? '';
    return {
      'cotizacionId': cotizacionId,
      'fechaInicio': Dia.aApi(fechaInicio),
      'fechaEntregaPrevista': Dia.aApi(fechaEntregaPrevista),
      'duracionEstimadaDias': ?duracionEstimadaDias,
      if (n.isNotEmpty) 'notas': n,
      if (c.isNotEmpty) 'comentario': c,
    };
  }
}

/// Cuerpo de `PATCH /admin/pedidos/:id/estado` [RF-13].
class DatosCambioEstado {
  const DatosCambioEstado({
    required this.estado,
    this.comentario,
    this.pagoSaldo,
  });

  final EstadoPedido estado;
  final String? comentario;

  /// Pago final al entregar (solo con ENTREGADO).
  final DatosPagoSaldo? pagoSaldo;

  Map<String, Object?> aJson() {
    final c = comentario?.trim() ?? '';
    return {
      'estado': estado.api,
      if (c.isNotEmpty) 'comentario': c,
      if (estado == EstadoPedido.entregado && pagoSaldo != null)
        'pagoSaldo': pagoSaldo!.aJson(),
    };
  }
}

/// Cuerpo de `PATCH /admin/pedidos/:id`: solo los campos que cambian.
/// `notas` vacía → `null` (borra las notas). Nunca el precio (RN-02).
class DatosEdicionPedido {
  const DatosEdicionPedido({
    this.fechaInicio,
    this.fechaEntregaPrevista,
    this.duracionEstimadaDias,
    this.cambiaNotas = false,
    this.notas,
  });

  final DateTime? fechaInicio;
  final DateTime? fechaEntregaPrevista;
  final int? duracionEstimadaDias;
  final bool cambiaNotas;
  final String? notas;

  bool get vacio => aJson().isEmpty;

  Map<String, Object?> aJson() {
    final n = notas?.trim() ?? '';
    return {
      if (fechaInicio != null) 'fechaInicio': Dia.aApi(fechaInicio!),
      if (fechaEntregaPrevista != null)
        'fechaEntregaPrevista': Dia.aApi(fechaEntregaPrevista!),
      'duracionEstimadaDias': ?duracionEstimadaDias,
      if (cambiaNotas) 'notas': n.isEmpty ? null : n,
    };
  }
}

/// Validaciones de los formularios, iguales a las del servidor. Las que
/// dependen del pedido guardado (duración dentro del intervalo) las aplica
/// el servidor y llegan como 400 en su campo.
abstract final class ValidacionesPedido {
  static const maximoNotas = 2000;
  static const maximoComentario = 500;
  static const duracionMaxima = 731;
  static const diasMaximosAntelacion = 730;

  static String? notas(String? texto) =>
      (texto ?? '').trim().length > maximoNotas
      ? 'Las notas no pueden superar $maximoNotas caracteres.'
      : null;

  static String? comentario(String? texto) =>
      (texto ?? '').trim().length > maximoComentario
      ? 'El comentario no puede superar $maximoComentario caracteres.'
      : null;

  /// Vacía = el servidor decide; si no, entero de 1 a 731.
  static String? duracion(String? texto) {
    final t = (texto ?? '').trim();
    if (t.isEmpty) {
      return null;
    }
    final n = int.tryParse(t);
    if (n == null || n < 1 || n > duracionMaxima) {
      return 'Escribe un número entero de días entre 1 y $duracionMaxima.';
    }
    return null;
  }

  /// Fecha de inicio: obligatoria, desde [hoy] (si [exigirDesdeHoy]) y como
  /// mucho a dos años.
  static String? fechaInicio(
    DateTime? fecha, {
    required DateTime hoy,
    bool exigirDesdeHoy = true,
  }) {
    if (fecha == null) {
      return 'Escribe la fecha de inicio (dd/mm/aaaa).';
    }
    if (exigirDesdeHoy && fecha.isBefore(hoy)) {
      return 'La fecha de inicio debe ser a partir de hoy '
          '(${Dia.formato(hoy)}).';
    }
    return _maxima(fecha, hoy, 'La fecha de inicio');
  }

  /// Fecha de entrega: obligatoria, no anterior al inicio y como mucho a dos
  /// años.
  static String? fechaEntrega(
    DateTime? fecha, {
    required DateTime? inicio,
    required DateTime hoy,
  }) {
    if (fecha == null) {
      return 'Escribe la fecha de entrega (dd/mm/aaaa).';
    }
    if (inicio != null && fecha.isBefore(inicio)) {
      return 'La fecha de entrega no puede ser anterior a la fecha de inicio.';
    }
    return _maxima(fecha, hoy, 'La fecha de entrega');
  }

  static String? _maxima(DateTime fecha, DateTime hoy, String sujeto) {
    final maxima = DateTime(
      hoy.year,
      hoy.month,
      hoy.day + diasMaximosAntelacion,
    );
    return fecha.isAfter(maxima)
        ? '$sujeto no puede ser posterior al ${Dia.formato(maxima)}.'
        : null;
  }
}

/// Contrato de los pedidos de la administradora.
abstract interface class PedidosRepository {
  Future<Paginado<PedidoResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoPedido? estado,
    DateTime? entregaDesde,
    DateTime? entregaHasta,
  });

  Future<PedidoDetalle> obtener(String id);

  /// 201 con el detalle; 409 si la cotización no está ACEPTADA o ya tiene
  /// pedido; 404 si no existe; 400 por campo.
  Future<PedidoDetalle> crear(DatosNuevoPedido datos);

  /// 200; 409 si la transición no es válida.
  Future<PedidoDetalle> cambiarEstado(String id, DatosCambioEstado datos);

  /// 200; 409 si el pedido está ENTREGADO o CANCELADO; 400 por campo.
  Future<PedidoDetalle> editar(String id, DatosEdicionPedido datos);
}
