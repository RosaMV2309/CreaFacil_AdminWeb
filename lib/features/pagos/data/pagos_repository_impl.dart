import '../../../core/datos/lector_json.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../agenda/data/agenda_repository_impl.dart';
import '../../catalogo/data/catalogo_modelos.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../pedidos/data/pedidos_repository_impl.dart';
import '../../pedidos/domain/pedido.dart';
import '../domain/pago.dart';

/// Conversión del JSON de los pagos (PR #20 del backend).
abstract final class PagosModelos {
  /// Resumen de pagos. Los campos de los abonos (4.8a) se leen si vienen; con
  /// un servidor anterior se toman de los antiguos (anticipo y saldo
  /// pendientes tal como los dio el servidor).
  static ResumenPagos resumen(Object? json) {
    final m = LectorJson.mapa(json);
    final anticipo = Precio.desdeApi(m['anticipo']);
    final saldo = Precio.desdeApi(m['saldo']);
    final estadoAnticipo = EstadoAnticipo.desdeApi(m['estadoAnticipo']);
    final estadoSaldo = EstadoSaldo.desdeApi(m['estadoSaldo']);
    final anticipoConfirmado = _booleano(m, 'anticipoConfirmado');
    final saldoPagado = _booleano(m, 'saldoPagado');
    const cero = Precio.centavos(0);
    Precio opcional(String clave, Precio anterior) =>
        m[clave] == null ? anterior : Precio.desdeApi(m[clave]);
    // Compatibilidad: lo pendiente era el anticipo o, tras él, el saldo.
    final pendienteAnterior = estadoAnticipo == EstadoAnticipo.pendiente
        ? anticipo
        : (estadoSaldo == EstadoSaldo.pendiente ? saldo : cero);
    return ResumenPagos(
      porcentajeAnticipo: LectorJson.entero(m, 'porcentajeAnticipo'),
      anticipo: anticipo,
      saldo: saldo,
      estadoAnticipo: estadoAnticipo,
      estadoSaldo: estadoSaldo,
      anticipoConfirmado: anticipoConfirmado,
      saldoPagado: saldoPagado,
      totalPagado: Precio.desdeApi(m['totalPagado']),
      minimo: opcional('minimo', anticipo),
      totalEnRevision: opcional('totalEnRevision', cero),
      saldoPendiente: opcional(
        'saldoPendiente',
        saldoPagado ? cero : (anticipoConfirmado ? saldo : pendienteAnterior),
      ),
      maximoPermitido: opcional('maximoPermitido', pendienteAnterior),
      faltaParaMinimo: opcional(
        'faltaParaMinimo',
        anticipoConfirmado ? cero : anticipo,
      ),
    );
  }

  static PersonaPago? _persona(Object? json) {
    final m = LectorJson.mapaOpcional(json);
    return m == null
        ? null
        : PersonaPago(
            id: LectorJson.texto(m, 'id'),
            nombre: LectorJson.texto(m, 'nombre'),
          );
  }

  static Pago pago(Object? json) {
    final m = LectorJson.mapa(json);
    return Pago(
      id: LectorJson.texto(m, 'id'),
      tipo: TipoPago.desdeApi(m['tipo']),
      metodo: MetodoPago.desdeApi(m['metodo']),
      monto: Precio.desdeApi(m['monto']),
      estado: EstadoPago.desdeApi(m['estado']),
      referencia: LectorJson.textoOpcional(m, 'referencia'),
      fechaPago: Dia.desdeApi(m['fechaPago']),
      motivoRechazo: LectorJson.textoOpcional(m, 'motivoRechazo'),
      tieneComprobante: _booleano(m, 'tieneComprobante'),
      creadoEn: LectorJson.instante(m, 'creadoEn'),
      revisadoEn: LectorJson.instanteOpcional(m, 'revisadoEn'),
      comentario: LectorJson.textoOpcional(m, 'comentario'),
      registradoPor:
          _persona(m['registradoPor']) ??
          (throw const FormatException('Falta registradoPor')),
      revisadoPor: _persona(m['revisadoPor']),
    );
  }

  static PagoBandeja bandeja(Object? json) {
    final m = LectorJson.mapa(json);
    final p = pago(m);
    final pedido = LectorJson.mapa(m['pedido']);
    return PagoBandeja(
      id: p.id,
      tipo: p.tipo,
      metodo: p.metodo,
      monto: p.monto,
      estado: p.estado,
      referencia: p.referencia,
      fechaPago: p.fechaPago,
      motivoRechazo: p.motivoRechazo,
      tieneComprobante: p.tieneComprobante,
      creadoEn: p.creadoEn,
      revisadoEn: p.revisadoEn,
      comentario: p.comentario,
      registradoPor: p.registradoPor,
      revisadoPor: p.revisadoPor,
      pedidoId: LectorJson.texto(pedido, 'id'),
      estadoPedido: EstadoPedido.desdeApi(pedido['estado']),
      precioAcordado: Precio.desdeApi(pedido['precioAcordado']),
      cliente: PedidosModelos.cliente(m['cliente']),
      avisoAgenda: AgendaModelos.avisoOpcional(m['avisoAgenda']),
    );
  }

  static PagoPedido pagoPedido(Object? json) {
    final m = LectorJson.mapa(json);
    final plazo = m['plazoAnticipoHoras'];
    return PagoPedido(
      pedidoId: LectorJson.texto(m, 'pedidoId'),
      estadoPedido: EstadoPedido.desdeApi(m['estadoPedido']),
      precioAcordado: Precio.desdeApi(m['precioAcordado']),
      resumen: resumen(m),
      ocupaAgenda: _booleano(m, 'ocupaAgenda'),
      plazoAnticipoHoras: plazo is int ? plazo : null,
      anticipoVenceEn: LectorJson.instanteOpcional(m, 'anticipoVenceEn'),
      anticipoVencido: _booleano(m, 'anticipoVencido'),
      politicaDevolucion: LectorJson.textoOpcional(m, 'politicaDevolucion'),
      cliente: PedidosModelos.cliente(m['cliente']),
      pagos: [for (final p in LectorJson.lista(m, 'pagosRegistrados')) pago(p)],
      avisoAgenda: AgendaModelos.avisoOpcional(m['avisoAgenda']),
    );
  }

  static ConfiguracionPagos configuracion(Object? json) {
    final m = LectorJson.mapa(json);
    final plazo = m['plazoAnticipoHoras'];
    final por = LectorJson.mapaOpcional(m['actualizadaPor']);
    return ConfiguracionPagos(
      configurada: _booleano(m, 'configurada'),
      banco: LectorJson.texto(m, 'banco'),
      tipoCuenta: TipoCuenta.desdeApi(m['tipoCuenta']),
      numeroCuenta: LectorJson.textoOpcional(m, 'numeroCuenta'),
      titular: LectorJson.textoOpcional(m, 'titular'),
      cedulaTitular: LectorJson.textoOpcional(m, 'cedulaTitular'),
      porcentajeAnticipo: LectorJson.entero(m, 'porcentajeAnticipo'),
      plazoAnticipoHoras: plazo is int ? plazo : null,
      politicaDevolucion: LectorJson.textoOpcional(m, 'politicaDevolucion'),
      actualizadaPor: por == null ? null : LectorJson.texto(por, 'nombre'),
      actualizadaEn: LectorJson.instanteOpcional(m, 'actualizadaEn'),
    );
  }

  static EnlaceComprobante enlace(Object? json) {
    final m = LectorJson.mapa(json);
    return EnlaceComprobante(
      url: LectorJson.textoOpcional(m, 'url'),
      caducaEn: LectorJson.instanteOpcional(m, 'caducaEn'),
    );
  }

  static bool _booleano(Map<String, Object?> m, String clave) {
    final v = m[clave];
    if (v is bool) {
      return v;
    }
    throw FormatException('Falta el booleano $clave');
  }
}

/// Pagos contra `/admin/configuracion-pagos`, `/admin/pagos` y
/// `/admin/pedidos/:id/pago(s)` (Bearer de ADMIN).
class PagosRepositoryImpl implements PagosRepository {
  PagosRepositoryImpl(this._api);

  final ApiClient _api;

  static const rutaConfiguracion = '/admin/configuracion-pagos';
  static const rutaPagos = '/admin/pagos';
  static const rutaPedidos = '/admin/pedidos';

  @override
  Future<ConfiguracionPagos> obtenerConfiguracion() async {
    final r = await _api.get(rutaConfiguracion);
    return leerRespuesta(() => PagosModelos.configuracion(r.data));
  }

  @override
  Future<ConfiguracionPagos> guardarConfiguracion(
    DatosConfiguracionPagos datos,
  ) async {
    final r = await _api.put(rutaConfiguracion, datos: datos.aJson());
    return leerRespuesta(() => PagosModelos.configuracion(r.data));
  }

  @override
  Future<PagoPedido> pagoDePedido(String pedidoId) async {
    final r = await _api.get('$rutaPedidos/$pedidoId/pago');
    return leerRespuesta(() => PagosModelos.pagoPedido(r.data));
  }

  @override
  Future<PagoPedido> registrar(String pedidoId, DatosPagoAdmin datos) async {
    final metodo = datos.metodo == MetodoPago.efectivo
        ? 'efectivo'
        : 'transferencia';
    final r = await _api.post(
      '$rutaPedidos/$pedidoId/pagos/$metodo',
      datos: datos.aJson(),
    );
    return leerRespuesta(() => PagosModelos.pagoPedido(r.data));
  }

  @override
  Future<Paginado<PagoBandeja>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoPago? estado,
    TipoPago? tipo,
  }) async {
    final r = await _api.get(
      rutaPagos,
      consulta: {
        'pagina': pagina,
        'porPagina': porPagina,
        'estado': ?estado?.api,
        'tipo': ?tipo?.api,
      },
    );
    return leerRespuesta(
      () => CatalogoModelos.paginado(r.data, PagosModelos.bandeja),
    );
  }

  @override
  Future<PagoBandeja> confirmar(String pagoId) async {
    final r = await _api.patch('$rutaPagos/$pagoId/confirmar');
    return leerRespuesta(() => PagosModelos.bandeja(r.data));
  }

  @override
  Future<PagoBandeja> rechazar(String pagoId, String motivo) async {
    final r = await _api.patch(
      '$rutaPagos/$pagoId/rechazar',
      datos: {'motivo': motivo.trim()},
    );
    return leerRespuesta(() => PagosModelos.bandeja(r.data));
  }

  @override
  Future<EnlaceComprobante> comprobante(String pagoId) async {
    final r = await _api.get('$rutaPagos/$pagoId/comprobante');
    return leerRespuesta(() => PagosModelos.enlace(r.data));
  }
}
