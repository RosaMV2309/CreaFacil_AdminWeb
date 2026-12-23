import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/agenda/domain/agenda.dart';
import 'package:creafacil_admin/features/catalogo/domain/entidades_catalogo.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/pagos/domain/pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/pagos_providers.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:flutter_riverpod/misc.dart';

import 'pedidos_falso.dart';

Precio _p(String t) => Precio.intentar(t)!;

const _admin = PersonaPago(id: 'a1', nombre: 'Rosa Admin');
const _cliente = PersonaPago(id: 'u1', nombre: 'Ana Cliente');

/// Datos ficticios (nunca reales): cuenta 0000000000, cédula 1700000001.
const configuracionFicticia = ConfiguracionPagos(
  configurada: true,
  banco: 'Banco Pichincha',
  tipoCuenta: TipoCuenta.ahorros,
  numeroCuenta: '0000000000',
  titular: '[newman] Titular de prueba',
  cedulaTitular: '1700000001',
  porcentajeAnticipo: 50,
  plazoAnticipoHoras: 48,
  politicaDevolucion: 'Se devuelve el anticipo si se cancela con 3 días.',
  actualizadaPor: 'Rosa Admin',
);

const configuracionVacia = ConfiguracionPagos(
  configurada: false,
  banco: 'Banco Pichincha',
  porcentajeAnticipo: 50,
);

/// Resumen ficticio. Los campos de los abonos que no se indican se derivan
/// AQUÍ (solo en las pruebas, imitando al servidor): precio = anticipo +
/// saldo; saldoPendiente = precio − total; máximo = saldoPendiente − en
/// revisión; falta = mínimo − total.
ResumenPagos resumenPrueba({
  String anticipo = '19.32',
  String saldo = '19.31',
  EstadoAnticipo estadoAnticipo = EstadoAnticipo.pendiente,
  EstadoSaldo estadoSaldo = EstadoSaldo.pendiente,
  String total = '0.00',
  String enRevision = '0.00',
  String? saldoPendiente,
  String? maximo,
  String? falta,
}) {
  int c(String t) => _p(t).centavos;
  Precio n(int v) => Precio.centavos(v < 0 ? 0 : v);
  final pendiente = saldoPendiente == null
      ? n(c(anticipo) + c(saldo) - c(total))
      : _p(saldoPendiente);
  return ResumenPagos(
    porcentajeAnticipo: 50,
    anticipo: _p(anticipo),
    saldo: _p(saldo),
    estadoAnticipo: estadoAnticipo,
    estadoSaldo: estadoSaldo,
    anticipoConfirmado:
        estadoAnticipo == EstadoAnticipo.confirmado ||
        estadoAnticipo == EstadoAnticipo.noAplica,
    saldoPagado: estadoSaldo == EstadoSaldo.pagado,
    totalPagado: _p(total),
    minimo: _p(anticipo),
    totalEnRevision: _p(enRevision),
    saldoPendiente: pendiente,
    maximoPermitido: maximo == null
        ? n(pendiente.centavos - c(enRevision))
        : _p(maximo),
    faltaParaMinimo: falta == null ? n(c(anticipo) - c(total)) : _p(falta),
  );
}

Pago pagoPrueba({
  String id = 'g1',
  TipoPago tipo = TipoPago.anticipo,
  MetodoPago metodo = MetodoPago.transferencia,
  String monto = '19.32',
  EstadoPago estado = EstadoPago.pendienteRevision,
  String? referencia = 'ABC123',
  bool comprobante = true,
  String? motivo,
  String? comentario,
}) => Pago(
  id: id,
  tipo: tipo,
  metodo: metodo,
  monto: _p(monto),
  estado: estado,
  referencia: referencia,
  fechaPago: DateTime(2026, 12, 9),
  tieneComprobante: comprobante,
  creadoEn: DateTime(2026, 12, 9, 15),
  registradoPor: comprobante ? _cliente : _admin,
  revisadoPor: estado == EstadoPago.pendienteRevision ? null : _admin,
  revisadoEn: estado == EstadoPago.pendienteRevision
      ? null
      : DateTime(2026, 12, 10, 8),
  motivoRechazo: motivo,
  comentario: comentario,
);

PagoBandeja bandejaPrueba({
  String id = 'g1',
  String pedidoId = 'p1',
  String cliente = 'Ana Cliente',
  TipoPago tipo = TipoPago.anticipo,
  EstadoPago estado = EstadoPago.pendienteRevision,
  String monto = '19.32',
  String? referencia = 'ABC123',
  bool comprobante = true,
  String? motivo,
  AvisoAgenda? avisoAgenda,
}) {
  final g = pagoPrueba(
    id: id,
    tipo: tipo,
    estado: estado,
    monto: monto,
    referencia: referencia,
    comprobante: comprobante,
    motivo: motivo,
  );
  return PagoBandeja(
    id: g.id,
    tipo: g.tipo,
    metodo: g.metodo,
    monto: g.monto,
    estado: g.estado,
    referencia: g.referencia,
    fechaPago: g.fechaPago,
    tieneComprobante: g.tieneComprobante,
    creadoEn: g.creadoEn,
    registradoPor: g.registradoPor,
    revisadoPor: g.revisadoPor,
    revisadoEn: g.revisadoEn,
    motivoRechazo: g.motivoRechazo,
    pedidoId: pedidoId,
    avisoAgenda: avisoAgenda,
    estadoPedido: EstadoPedido.pendiente,
    precioAcordado: _p('38.63'),
    cliente: ClienteContacto(
      id: 'u-$id',
      nombre: cliente,
      email: 'cliente-$id@correo.test',
    ),
  );
}

PagoPedido pagoPedidoPrueba({
  String pedidoId = 'p1',
  EstadoPedido estadoPedido = EstadoPedido.pendiente,
  ResumenPagos? resumen,
  bool ocupaAgenda = false,
  bool vencido = false,
  DateTime? venceEn,
  List<Pago> pagos = const [],
}) => PagoPedido(
  pedidoId: pedidoId,
  estadoPedido: estadoPedido,
  precioAcordado: _p('38.63'),
  resumen: resumen ?? resumenPrueba(),
  ocupaAgenda: ocupaAgenda,
  anticipoVencido: vencido,
  anticipoVenceEn: venceEn,
  plazoAnticipoHoras: venceEn == null ? null : 48,
  cliente: ClienteContacto(
    id: 'u-$pedidoId',
    nombre: 'Ana Cliente',
    email: 'cliente-$pedidoId@correo.test',
  ),
  pagos: pagos,
);

/// Repositorio en memoria que imita a los pagos del PR #20: exige el monto
/// pendiente exacto (400 en `monto`) y solo revisa pagos PENDIENTE_REVISION
/// (409).
class RepositorioPagosFalso implements PagosRepository {
  RepositorioPagosFalso({
    this.configuracion = configuracionVacia,
    Map<String, PagoPedido>? pagosPedido,
    List<PagoBandeja>? bandeja,
  }) : pagosPedido = {...?pagosPedido},
       bandeja = [...?bandeja];

  ConfiguracionPagos configuracion;
  final Map<String, PagoPedido> pagosPedido;
  final List<PagoBandeja> bandeja;
  ApiException? errorGuardar;
  ApiException? errorListar;
  ApiException? errorRegistrar;
  ApiException? errorComprobante;

  /// `avisoAgenda` al registrar o confirmar un ANTICIPO (5.2).
  AvisoAgenda? avisoAgenda;

  /// Simula que otra sesión revisó el pago antes (→ 409).
  EstadoPago? estadoAntesDeRevisar;

  /// Enlaces que devuelve `comprobante`, en orden (el último se repite).
  List<EnlaceComprobante> enlaces = [
    EnlaceComprobante(
      url: 'https://api.test/comprobante.png',
      caducaEn: DateTime(2026, 12, 10, 11),
    ),
  ];
  final llamadas = <String>[];
  final cuerpos = <Map<String, Object?>>[];

  @override
  Future<ConfiguracionPagos> obtenerConfiguracion() async {
    llamadas.add('configuracion');
    return configuracion;
  }

  @override
  Future<ConfiguracionPagos> guardarConfiguracion(
    DatosConfiguracionPagos datos,
  ) async {
    llamadas.add('guardarConfiguracion');
    cuerpos.add(datos.aJson());
    if (errorGuardar != null) throw errorGuardar!;
    return configuracion = ConfiguracionPagos(
      configurada: true,
      banco: datos.banco,
      tipoCuenta: datos.tipoCuenta,
      numeroCuenta: datos.numeroCuenta,
      titular: datos.titular,
      cedulaTitular: datos.cedulaTitular,
      porcentajeAnticipo: datos.porcentajeAnticipo,
      plazoAnticipoHoras: datos.plazoAnticipoHoras,
      politicaDevolucion: datos.politicaDevolucion,
      actualizadaPor: 'Rosa Admin',
      actualizadaEn: DateTime(2026, 12, 10, 10),
    );
  }

  @override
  Future<PagoPedido> pagoDePedido(String pedidoId) async {
    llamadas.add('pago:$pedidoId');
    return pagosPedido[pedidoId] ?? pagoPedidoPrueba(pedidoId: pedidoId);
  }

  @override
  Future<PagoPedido> registrar(String pedidoId, DatosPagoAdmin datos) async {
    llamadas.add(
      'registrar:$pedidoId:${datos.metodo.api}:${datos.monto.textoApi}',
    );
    cuerpos.add(datos.aJson());
    if (errorRegistrar != null) throw errorRegistrar!;
    final actual = await pagoDePedido(pedidoId);
    final r = actual.resumen;
    // Como el servidor (4.8a): 409 si no queda nada; 400 si supera el tope.
    if (!r.puedeAbonar) {
      throw conflicto(
        r.saldoPendiente.centavos == 0
            ? 'Este pedido ya está pagado: no queda nada por abonar.'
            : 'Los abonos en revisión ya cubren todo lo que falta. Espera la '
                  'verificación de la encargada.',
      );
    }
    if (datos.monto.compareTo(r.maximoPermitido) > 0) {
      throw validacion(
        'monto',
        'El abono no puede superar \$ ${r.maximoPermitido.textoApi}: es lo '
            'que falta por pagar, contando los abonos en revisión.',
      );
    }
    final total = Precio.centavos(
      r.totalPagado.centavos + datos.monto.centavos,
    );
    final alcanza = total.compareTo(r.minimo) >= 0;
    final pagado = total.centavos >= r.anticipo.centavos + r.saldo.centavos;
    final nuevo = PagoPedido(
      pedidoId: pedidoId,
      estadoPedido: actual.estadoPedido,
      precioAcordado: actual.precioAcordado,
      resumen: resumenPrueba(
        anticipo: r.anticipo.textoApi,
        saldo: r.saldo.textoApi,
        estadoAnticipo: alcanza ? EstadoAnticipo.confirmado : r.estadoAnticipo,
        estadoSaldo: pagado ? EstadoSaldo.pagado : r.estadoSaldo,
        total: total.textoApi,
        enRevision: r.totalEnRevision.textoApi,
      ),
      ocupaAgenda: alcanza || actual.ocupaAgenda,
      avisoAgenda: alcanza && !actual.ocupaAgenda ? avisoAgenda : null,
      anticipoVencido: false,
      cliente: actual.cliente,
      pagos: [
        ...actual.pagos,
        pagoPrueba(
          id: 'g${actual.pagos.length + 10}',
          tipo: TipoPago.abono,
          metodo: datos.metodo,
          monto: datos.monto.textoApi,
          estado: EstadoPago.confirmado,
          referencia: datos.aJson()['referencia'] as String?,
          comprobante: false,
          comentario: datos.aJson()['comentario'] as String?,
        ),
      ],
    );
    pagosPedido[pedidoId] = nuevo;
    return nuevo;
  }

  @override
  Future<Paginado<PagoBandeja>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoPago? estado,
    TipoPago? tipo,
  }) async {
    llamadas.add(
      'listar:$pagina:${estado?.api ?? 'todos'}:${tipo?.api ?? '-'}',
    );
    if (errorListar != null) throw errorListar!;
    final filtrados = [
      for (final p in bandeja)
        if ((estado == null || p.estado == estado) &&
            (tipo == null || p.tipo == tipo))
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

  Future<PagoBandeja> _revisar(String id, EstadoPago nuevo, String? motivo) {
    final i = bandeja.indexWhere((p) => p.id == id);
    var actual = bandeja[i];
    if (estadoAntesDeRevisar != null) {
      actual = bandejaPrueba(id: id, estado: estadoAntesDeRevisar!);
      bandeja[i] = actual;
    }
    if (!actual.porRevisar) {
      throw conflicto(
        'Solo se puede revisar un pago pendiente de revisión. Este pago está '
        '${actual.estado.etiqueta.toLowerCase()}.',
      );
    }
    final r = bandejaPrueba(
      id: id,
      pedidoId: actual.pedidoId,
      estado: nuevo,
      motivo: motivo,
      avisoAgenda:
          nuevo == EstadoPago.confirmado && actual.tipo != TipoPago.saldo
          ? avisoAgenda
          : null,
    );
    bandeja[i] = r;
    return Future.value(r);
  }

  @override
  Future<PagoBandeja> confirmar(String pagoId) {
    llamadas.add('confirmar:$pagoId');
    return _revisar(pagoId, EstadoPago.confirmado, null);
  }

  @override
  Future<PagoBandeja> rechazar(String pagoId, String motivo) {
    llamadas.add('rechazar:$pagoId:$motivo');
    return _revisar(pagoId, EstadoPago.rechazado, motivo);
  }

  @override
  Future<EnlaceComprobante> comprobante(String pagoId) async {
    llamadas.add('comprobante:$pagoId');
    if (errorComprobante != null) throw errorComprobante!;
    return enlaces.length > 1 ? enlaces.removeAt(0) : enlaces.first;
  }
}

List<Override> pagosSimulados([RepositorioPagosFalso? repo]) => [
  pagosRepositoryProvider.overrideWithValue(repo ?? RepositorioPagosFalso()),
];
