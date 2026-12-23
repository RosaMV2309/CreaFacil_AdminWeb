import '../../../core/fechas/dia.dart';
import '../../agenda/domain/agenda.dart';
import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../pedidos/domain/pedido.dart';
import 'resumen_pagos.dart';

export 'resumen_pagos.dart';

/// Pagos del panel (borrador DERCAS v1.1; RN-02, RN-05, RF-13, RNF-01).
///
/// El sistema no cobra: solo registra y verifica pagos hechos fuera de la
/// app. Los montos, los estados y los permisos los decide el servidor.

/// Usuario que registró o revisó un pago.
class PersonaPago {
  const PersonaPago({required this.id, required this.nombre});

  final String id;
  final String nombre;
}

/// Pago tal como lo ve la administradora.
class Pago {
  const Pago({
    required this.id,
    required this.tipo,
    required this.metodo,
    required this.monto,
    required this.estado,
    required this.fechaPago,
    required this.tieneComprobante,
    required this.creadoEn,
    required this.registradoPor,
    this.referencia,
    this.motivoRechazo,
    this.revisadoEn,
    this.comentario,
    this.revisadoPor,
  });

  final String id;
  final TipoPago tipo;
  final MetodoPago metodo;
  final Precio monto;
  final EstadoPago estado;
  final String? referencia;
  final DateTime fechaPago;
  final String? motivoRechazo;
  final bool tieneComprobante;
  final DateTime creadoEn;
  final DateTime? revisadoEn;

  /// Comentario interno (el cliente no lo ve).
  final String? comentario;
  final PersonaPago registradoPor;
  final PersonaPago? revisadoPor;

  bool get porRevisar => estado == EstadoPago.pendienteRevision;
}

/// Fila de la bandeja `GET /admin/pagos`: el pago con su pedido y cliente.
class PagoBandeja extends Pago {
  const PagoBandeja({
    required super.id,
    required super.tipo,
    required super.metodo,
    required super.monto,
    required super.estado,
    required super.fechaPago,
    required super.tieneComprobante,
    required super.creadoEn,
    required super.registradoPor,
    required this.pedidoId,
    required this.estadoPedido,
    required this.precioAcordado,
    required this.cliente,
    super.referencia,
    super.motivoRechazo,
    super.revisadoEn,
    super.comentario,
    super.revisadoPor,
    this.avisoAgenda,
  });

  final String pedidoId;

  /// Al confirmar un ANTICIPO: cruces de agenda del pedido (RN-04, no
  /// bloquea). `null` en el resto de casos.
  final AvisoAgenda? avisoAgenda;
  final EstadoPedido estadoPedido;
  final Precio precioAcordado;
  final ClienteContacto cliente;
}

/// `GET /admin/pedidos/:id/pago`.
class PagoPedido {
  const PagoPedido({
    required this.pedidoId,
    required this.estadoPedido,
    required this.precioAcordado,
    required this.resumen,
    required this.ocupaAgenda,
    required this.anticipoVencido,
    required this.cliente,
    required this.pagos,
    this.plazoAnticipoHoras,
    this.anticipoVenceEn,
    this.politicaDevolucion,
    this.avisoAgenda,
  });

  final String pedidoId;

  /// Al registrar un ANTICIPO: cruces de agenda del pedido (RN-04, no
  /// bloquea). `null` en el resto de casos.
  final AvisoAgenda? avisoAgenda;
  final EstadoPedido estadoPedido;
  final Precio precioAcordado;
  final ResumenPagos resumen;

  /// RN-06 (propuesta): el pedido ocupa la agenda con el anticipo confirmado.
  final bool ocupaAgenda;
  final int? plazoAnticipoHoras;
  final DateTime? anticipoVenceEn;

  /// Solo informativo: no cancela nada.
  final bool anticipoVencido;
  final String? politicaDevolucion;
  final ClienteContacto cliente;
  final List<Pago> pagos;

  /// Se puede registrar un abono si el pedido no está cancelado y el
  /// servidor deja abonar algo (`maximoPermitido` > 0).
  bool get puedeRegistrar =>
      estadoPedido != EstadoPedido.cancelado && resumen.puedeAbonar;
}

/// Enlace temporal de un comprobante (`url` `null` si no está disponible).
class EnlaceComprobante {
  const EnlaceComprobante({this.url, this.caducaEn});

  final String? url;
  final DateTime? caducaEn;
}

/// Cuerpo de `POST /admin/pedidos/:id/pagos/efectivo|transferencia`.
class DatosPagoAdmin {
  const DatosPagoAdmin({
    required this.metodo,
    required this.monto,
    required this.fechaPago,
    this.referencia,
    this.comentario,
  });

  /// Elige la ruta (no va en el cuerpo).
  final MetodoPago metodo;

  /// Monto del abono (> 0 y ≤ `maximoPermitido`; el servidor lo comprueba).
  /// No se envía `tipo`: el servidor lo ignora y registra un ABONO.
  final Precio monto;
  final DateTime fechaPago;
  final String? referencia;
  final String? comentario;

  Map<String, Object?> aJson() {
    final r = referencia?.trim() ?? '';
    final c = comentario?.trim() ?? '';
    return {
      'monto': monto.textoApi,
      'fechaPago': Dia.aApi(fechaPago),
      if (metodo == MetodoPago.transferencia) 'referencia': r,
      if (c.isNotEmpty) 'comentario': c,
    };
  }
}

/// Tipo de la cuenta del negocio.
enum TipoCuenta {
  ahorros('AHORROS', 'Ahorros'),
  corriente('CORRIENTE', 'Corriente');

  const TipoCuenta(this.api, this.etiqueta);

  final String api;
  final String etiqueta;

  static TipoCuenta? desdeApi(Object? valor) => valor == null
      ? null
      : values.firstWhere(
          (t) => t.api == valor,
          orElse: () => throw const FormatException('Tipo de cuenta no válido'),
        );
}

/// `GET /admin/configuracion-pagos` (sin configurar: `configurada` false,
/// Banco Pichincha y 50 %).
class ConfiguracionPagos {
  const ConfiguracionPagos({
    required this.configurada,
    required this.banco,
    required this.porcentajeAnticipo,
    this.tipoCuenta,
    this.numeroCuenta,
    this.titular,
    this.cedulaTitular,
    this.plazoAnticipoHoras,
    this.politicaDevolucion,
    this.actualizadaPor,
    this.actualizadaEn,
  });

  final bool configurada;
  final String banco;
  final TipoCuenta? tipoCuenta;
  final String? numeroCuenta;
  final String? titular;
  final String? cedulaTitular;
  final int porcentajeAnticipo;
  final int? plazoAnticipoHoras;
  final String? politicaDevolucion;
  final String? actualizadaPor;
  final DateTime? actualizadaEn;
}

/// Cuerpo de `PUT /admin/configuracion-pagos` (reemplaza todo).
class DatosConfiguracionPagos {
  const DatosConfiguracionPagos({
    required this.banco,
    required this.tipoCuenta,
    required this.numeroCuenta,
    required this.titular,
    required this.cedulaTitular,
    required this.porcentajeAnticipo,
    this.plazoAnticipoHoras,
    this.politicaDevolucion,
  });

  final String banco;
  final TipoCuenta tipoCuenta;
  final String numeroCuenta;
  final String titular;
  final String cedulaTitular;
  final int porcentajeAnticipo;

  /// `null` = sin plazo.
  final int? plazoAnticipoHoras;
  final String? politicaDevolucion;

  Map<String, Object?> aJson() {
    final politica = politicaDevolucion?.trim() ?? '';
    return {
      'banco': banco.trim(),
      'tipoCuenta': tipoCuenta.api,
      'numeroCuenta': numeroCuenta.trim(),
      'titular': titular.trim(),
      'cedulaTitular': cedulaTitular.trim(),
      'porcentajeAnticipo': porcentajeAnticipo,
      'plazoAnticipoHoras': plazoAnticipoHoras,
      'politicaDevolucion': politica.isEmpty ? null : politica,
    };
  }
}

/// Cédula ecuatoriana: 10 dígitos, provincia 01–24 o 30, tercer dígito 0–5
/// y dígito verificador módulo 10. Función pura; el servidor también la
/// valida y es quien manda.
bool esCedulaValida(String cedula) {
  final c = cedula.trim();
  if (!RegExp(r'^\d{10}$').hasMatch(c)) {
    return false;
  }
  final d = [for (final u in c.codeUnits) u - 48];
  final provincia = d[0] * 10 + d[1];
  if (!((provincia >= 1 && provincia <= 24) || provincia == 30) || d[2] > 5) {
    return false;
  }
  var suma = 0;
  for (var i = 0; i < 9; i++) {
    final p = d[i] * (i.isEven ? 2 : 1);
    suma += p > 9 ? p - 9 : p;
  }
  return (10 - suma % 10) % 10 == d[9];
}

/// Referencia normalizada como en el servidor (sin espacios ni guiones, en
/// mayúsculas).
String normalizarReferencia(String referencia) =>
    referencia.replaceAll(RegExp(r'[\s-]+'), '').toUpperCase();

/// Validaciones de los formularios de pagos, iguales a las del servidor.
abstract final class ValidacionesPagos {
  static const maximoComentario = 500;
  static const minimoMotivo = 5;
  static const maximoMotivo = 500;
  static const maximoPolitica = 2000;
  static const plazoMaximoHoras = 8760;

  static String? banco(String? t) {
    final v = (t ?? '').trim();
    return v.length < 2 || v.length > 80
        ? 'Escribe el banco (entre 2 y 80 caracteres).'
        : null;
  }

  static String? tipoCuenta(TipoCuenta? t) =>
      t == null ? 'Elige el tipo de cuenta.' : null;

  static String? numeroCuenta(String? t) =>
      RegExp(r'^\d{6,20}$').hasMatch((t ?? '').trim())
      ? null
      : 'El número de cuenta debe tener solo dígitos (entre 6 y 20).';

  static String? titular(String? t) {
    final v = (t ?? '').trim();
    return v.length < 3 || v.length > 120
        ? 'Escribe el titular (entre 3 y 120 caracteres).'
        : null;
  }

  static String? cedula(String? t) {
    final v = (t ?? '').trim();
    if (v.isEmpty) {
      return 'Escribe la cédula del titular.';
    }
    return esCedulaValida(v)
        ? null
        : 'La cédula no es válida: revisa los 10 dígitos (se comprueba el '
              'dígito verificador).';
  }

  static String? porcentaje(String? t) {
    final n = int.tryParse((t ?? '').trim());
    return n == null || n < 1 || n > 100
        ? 'Escribe un número entero entre 1 y 100.'
        : null;
  }

  /// Vacío = sin plazo.
  static String? plazo(String? t) {
    final v = (t ?? '').trim();
    if (v.isEmpty) {
      return null;
    }
    final n = int.tryParse(v);
    return n == null || n < 1 || n > plazoMaximoHoras
        ? 'Escribe un número entero de horas entre 1 y $plazoMaximoHoras, o '
              'déjalo vacío (sin plazo).'
        : null;
  }

  static String? politica(String? t) => (t ?? '').trim().length > maximoPolitica
      ? 'La política no puede superar $maximoPolitica caracteres.'
      : null;

  static String? referencia(String? t) {
    final v = normalizarReferencia((t ?? '').trim());
    if (v.isEmpty) {
      return 'Escribe la referencia de la transferencia.';
    }
    return RegExp(r'^[A-Z0-9]{4,30}$').hasMatch(v)
        ? null
        : 'La referencia debe tener entre 4 y 30 letras o números (los '
              'espacios y guiones no cuentan).';
  }

  /// Monto del abono: número con punto, > 0, máximo 2 decimales y no mayor
  /// que el [maximo] que dio el servidor (solo se compara; el servidor
  /// vuelve a comprobarlo y es quien manda).
  static String? monto(String? t, {required Precio maximo}) {
    final v = (t ?? '').trim();
    if (v.isEmpty) {
      return 'Escribe el monto del abono.';
    }
    if (v.contains(',')) {
      return 'Usa el punto como separador decimal (por ejemplo, 10.50).';
    }
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(v)) {
      return 'Escribe un número válido, por ejemplo 10.50.';
    }
    final p = Precio.intentar(v);
    if (p == null) {
      return 'El monto admite como máximo 2 decimales.';
    }
    if (p.centavos <= 0) {
      return 'El monto debe ser mayor que 0.';
    }
    return p.compareTo(maximo) > 0
        ? 'El abono no puede superar ${maximo.formateado}: es lo que falta '
              'por pagar, contando los abonos en revisión.'
        : null;
  }

  static String? comentario(String? t) =>
      (t ?? '').trim().length > maximoComentario
      ? 'El comentario no puede superar $maximoComentario caracteres.'
      : null;

  static String? motivo(String? t) {
    final v = (t ?? '').trim();
    if (v.length < minimoMotivo) {
      return 'Escribe el motivo del rechazo (al menos $minimoMotivo '
          'caracteres).';
    }
    return v.length > maximoMotivo
        ? 'El motivo no puede superar $maximoMotivo caracteres.'
        : null;
  }

  /// Fecha del pago: obligatoria, no posterior a [hoy] ni de hace más de un
  /// año.
  static String? fechaPago(DateTime? fecha, {required DateTime hoy}) {
    if (fecha == null) {
      return 'Escribe la fecha del pago (dd/mm/aaaa).';
    }
    final dia = Dia.de(hoy);
    if (fecha.isAfter(dia)) {
      return 'La fecha del pago no puede ser posterior a hoy.';
    }
    final minima = DateTime(dia.year, dia.month, dia.day - 365);
    return fecha.isBefore(minima)
        ? 'La fecha del pago no puede ser anterior al ${Dia.formato(minima)}.'
        : null;
  }
}

/// Contrato de los pagos de la administradora.
abstract interface class PagosRepository {
  Future<ConfiguracionPagos> obtenerConfiguracion();

  /// 200; 400 por campo.
  Future<ConfiguracionPagos> guardarConfiguracion(
    DatosConfiguracionPagos datos,
  );

  /// 404 si el pedido no existe.
  Future<PagoPedido> pagoDePedido(String pedidoId);

  /// 201 abono CONFIRMADO (con `avisoAgenda` si completa el mínimo); 400 en
  /// `monto` si supera `maximoPermitido`; 409 si ya no queda nada por abonar.
  Future<PagoPedido> registrar(String pedidoId, DatosPagoAdmin datos);

  Future<Paginado<PagoBandeja>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoPago? estado,
    TipoPago? tipo,
  });

  /// 409 si el pago ya no está pendiente de revisión.
  Future<PagoBandeja> confirmar(String pagoId);

  /// 409 si el pago ya no está pendiente de revisión; 400 en `motivo`.
  Future<PagoBandeja> rechazar(String pagoId, String motivo);

  Future<EnlaceComprobante> comprobante(String pagoId);
}
