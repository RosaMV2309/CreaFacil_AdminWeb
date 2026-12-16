import 'package:creafacil_admin/core/fechas/dia.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/agenda/domain/agenda.dart';
import 'package:creafacil_admin/features/catalogo/domain/entidades_catalogo.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/pagos/domain/resumen_pagos.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/pedidos_providers.dart';
import 'package:flutter_riverpod/misc.dart';

import 'cotizaciones_falso.dart';

/// «Hoy» fijo de las pruebas (10/12/2026, 10:00).
final hoyPrueba = DateTime(2026, 12, 10, 10);

ApiException conflicto(String mensaje) => ApiException(
  tipo: TipoErrorApi.desconocido,
  codigo: 'CONFLICTO',
  mensaje: mensaje,
  estadoHttp: 409,
);

ApiException validacion(String campo, String mensaje) => ApiException(
  tipo: TipoErrorApi.validacion,
  codigo: 'VALIDACION',
  mensaje: mensaje,
  estadoHttp: 400,
  detalles: [DetalleErrorApi(campo: campo, mensaje: mensaje)],
);

/// Pedido de prueba como lo devolvería el servidor.
PedidoDetalle pedidoPrueba({
  String id = 'p1',
  EstadoPedido estado = EstadoPedido.pendiente,
  String cliente = 'Ana Cliente',
  String? telefono = '0991234567',
  String servicio = 'Piñata personalizada',
  String precio = '38.63',
  DateTime? inicio,
  DateTime? entrega,
  int duracion = 5,
  String? notas = 'Usar papel metalizado',
  List<CambioPedido>? historial,
  CotizacionDetalle? cotizacion,
  SolicitudDelPedido? solicitud,
  ResumenPagos? pagos,
}) => PedidoDetalle(
  id: id,
  estado: estado,
  cliente: ClienteContacto(
    id: 'u-$id',
    nombre: cliente,
    email: 'cliente-$id@correo.test',
    telefono: telefono,
  ),
  servicio: ServicioVinculado(id: 's1', nombre: servicio),
  precioAcordado: Precio.intentar(precio)!,
  fechaInicio: inicio ?? DateTime(2026, 12, 15),
  fechaEntregaPrevista: entrega ?? DateTime(2026, 12, 20),
  duracionEstimadaDias: duracion,
  cotizacionId: cotizacion?.id ?? 'c1',
  solicitudId: solicitud?.id,
  creadoEn: DateTime(2026, 12, 10, 9),
  actualizadoEn: DateTime(2026, 12, 10, 9),
  notas: notas,
  historial:
      historial ??
      [
        CambioPedido(
          id: 'h1',
          estadoNuevo: EstadoPedido.pendiente,
          fecha: DateTime(2026, 12, 10, 9),
          usuario: 'Rosa Admin',
          comentario: 'Empezamos el lunes',
        ),
      ],
  cotizacion: cotizacion,
  solicitud: solicitud,
  pagos: pagos,
);

/// Repositorio en memoria que imita a `/admin/pedidos`: filtra, pagina,
/// aplica la tabla de transiciones del servidor (409 si no vale) y crea
/// pedidos solo desde cotizaciones ACEPTADAS sin pedido.
class RepositorioPedidosFalso implements PedidosRepository {
  RepositorioPedidosFalso([List<PedidoDetalle>? pedidos, this.cotizaciones])
    : pedidos = [...?pedidos];

  final List<PedidoDetalle> pedidos;

  /// Si se indica, `crear` lee y marca la cotización (como el servidor).
  final RepositorioCotizacionesFalso? cotizaciones;
  ApiException? errorListar;
  ApiException? errorObtener;
  ApiException? errorCrear;
  ApiException? errorEditar;

  /// Simula que otra sesión cambió el estado antes (→ 409).
  EstadoPedido? estadoAntesDeCambiar;

  /// `avisoPagos` que devuelve el cambio a ENTREGADO.
  List<String> avisoPagos = const [];

  /// `avisoAgenda` que devuelven crear y editar (5.2).
  AvisoAgenda? avisoAgenda;
  ApiException? errorCambiar;
  final llamadas = <String>[];
  final cuerpos = <Map<String, Object?>>[];

  @override
  Future<Paginado<PedidoResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoPedido? estado,
    DateTime? entregaDesde,
    DateTime? entregaHasta,
  }) async {
    llamadas.add(
      'listar:$pagina:${estado?.api ?? 'todos'}:'
      '${entregaDesde == null ? '-' : Dia.aApi(entregaDesde)}:'
      '${entregaHasta == null ? '-' : Dia.aApi(entregaHasta)}',
    );
    if (errorListar != null) throw errorListar!;
    final filtrados = [
      for (final p in pedidos)
        if ((estado == null || p.estado == estado) &&
            (entregaDesde == null ||
                !p.fechaEntregaPrevista.isBefore(entregaDesde)) &&
            (entregaHasta == null ||
                !p.fechaEntregaPrevista.isAfter(entregaHasta)))
          p,
    ];
    final total = filtrados.length;
    return Paginado(
      datos: filtrados.skip((pagina - 1) * porPagina).take(porPagina).toList(),
      pagina: pagina,
      porPagina: porPagina,
      total: total,
      totalPaginas: (total / porPagina).ceil(),
    );
  }

  @override
  Future<PedidoDetalle> obtener(String id) async {
    llamadas.add('obtener:$id');
    if (errorObtener != null) throw errorObtener!;
    return pedidos.firstWhere(
      (p) => p.id == id,
      orElse: () => throw const ApiException(
        tipo: TipoErrorApi.noEncontrado,
        codigo: 'NO_ENCONTRADO',
        mensaje: 'El pedido no existe.',
        estadoHttp: 404,
      ),
    );
  }

  @override
  Future<PedidoDetalle> crear(DatosNuevoPedido datos) async {
    llamadas.add('crear:${datos.cotizacionId}');
    cuerpos.add(datos.aJson());
    if (errorCrear != null) throw errorCrear!;
    final repo = cotizaciones;
    CotizacionDetalle? c;
    if (repo != null) {
      final i = repo.cotizaciones.indexWhere((x) => x.id == datos.cotizacionId);
      c = repo.cotizaciones[i];
      if (c.pedido != null) {
        throw conflicto('Esta cotización ya se convirtió en un pedido.');
      }
      if (c.estado != EstadoCotizacion.aceptada) {
        throw conflicto(
          'Solo se puede convertir en pedido una cotización aceptada.',
        );
      }
    }
    final id = 'p${pedidos.length + 1}';
    final nuevo = pedidoPrueba(
      id: id,
      precio: (c?.precioAcordado ?? Precio.intentar('38.63')!).textoApi,
      inicio: datos.fechaInicio,
      entrega: datos.fechaEntregaPrevista,
      duracion: datos.duracionEstimadaDias ?? 3,
      notas: datos.notas,
      cotizacion: c,
    );
    pedidos.add(nuevo);
    final respuesta = _con(nuevo, avisoAgenda: avisoAgenda);
    if (repo != null && c != null) {
      final i = repo.cotizaciones.indexOf(c);
      repo.cotizaciones[i] = RepositorioCotizacionesFalso.copia(
        c,
        pedido: PedidoVinculado(id: id, estado: EstadoPedido.pendiente),
      );
    }
    return respuesta;
  }

  @override
  Future<PedidoDetalle> cambiarEstado(
    String id,
    DatosCambioEstado datos,
  ) async {
    llamadas.add('estado:$id:${datos.estado.api}');
    cuerpos.add(datos.aJson());
    if (errorCambiar != null) throw errorCambiar!;
    final i = pedidos.indexWhere((p) => p.id == id);
    var actual = pedidos[i];
    if (estadoAntesDeCambiar != null) {
      actual = _con(actual, estado: estadoAntesDeCambiar);
      pedidos[i] = actual;
    }
    if (!actual.estado.siguientes.contains(datos.estado)) {
      throw conflicto(
        'Un pedido ${actual.estado.etiqueta.toLowerCase()} no puede pasar '
        'a ${datos.estado.etiqueta.toLowerCase()}.',
      );
    }
    final nuevo = _con(
      actual,
      estado: datos.estado,
      historial: [
        ...actual.historial,
        CambioPedido(
          id: 'h${actual.historial.length + 1}',
          estadoAnterior: actual.estado,
          estadoNuevo: datos.estado,
          fecha: DateTime(2026, 12, 11, 8),
          usuario: 'Rosa Admin',
          comentario: datos.aJson()['comentario'] as String?,
        ),
      ],
    );
    pedidos[i] = nuevo;
    return datos.estado == EstadoPedido.entregado
        ? _con(nuevo, avisoPagos: avisoPagos)
        : nuevo;
  }

  @override
  Future<PedidoDetalle> editar(String id, DatosEdicionPedido datos) async {
    llamadas.add('editar:$id');
    cuerpos.add(datos.aJson());
    if (errorEditar != null) throw errorEditar!;
    final i = pedidos.indexWhere((p) => p.id == id);
    final actual = pedidos[i];
    if (actual.estado.esFinal) {
      throw conflicto(
        'El pedido está ${actual.estado.etiqueta.toLowerCase()} y ya no se '
        'puede modificar.',
      );
    }
    final json = datos.aJson();
    final nuevo = _con(
      actual,
      inicio: datos.fechaInicio,
      entrega: datos.fechaEntregaPrevista,
      duracion: datos.duracionEstimadaDias,
      notas: json.containsKey('notas')
          ? (json['notas'] as String? ?? '')
          : null,
    );
    pedidos[i] = nuevo;
    return _con(nuevo, avisoAgenda: avisoAgenda);
  }

  static PedidoDetalle _con(
    PedidoDetalle p, {
    EstadoPedido? estado,
    List<CambioPedido>? historial,
    DateTime? inicio,
    DateTime? entrega,
    int? duracion,
    String? notas,
    List<String> avisoPagos = const [],
    AvisoAgenda? avisoAgenda,
  }) => PedidoDetalle(
    id: p.id,
    estado: estado ?? p.estado,
    cliente: p.cliente,
    servicio: p.servicio,
    precioAcordado: p.precioAcordado,
    fechaInicio: inicio ?? p.fechaInicio,
    fechaEntregaPrevista: entrega ?? p.fechaEntregaPrevista,
    duracionEstimadaDias: duracion ?? p.duracionEstimadaDias,
    cotizacionId: p.cotizacionId,
    solicitudId: p.solicitudId,
    creadoEn: p.creadoEn,
    actualizadoEn: p.actualizadoEn,
    historial: historial ?? p.historial,
    notas: notas == null ? p.notas : (notas.isEmpty ? null : notas),
    cotizacion: p.cotizacion,
    solicitud: p.solicitud,
    pagos: p.pagos,
    ocupaAgenda: p.ocupaAgenda,
    anticipoVenceEn: p.anticipoVenceEn,
    anticipoVencido: p.anticipoVencido,
    avisoPagos: avisoPagos,
    avisoAgenda: avisoAgenda,
  );
}

List<Override> pedidosSimulados([RepositorioPedidosFalso? repo]) => [
  pedidosRepositoryProvider.overrideWithValue(
    repo ?? RepositorioPedidosFalso(),
  ),
  relojProvider.overrideWithValue(() => hoyPrueba),
];
