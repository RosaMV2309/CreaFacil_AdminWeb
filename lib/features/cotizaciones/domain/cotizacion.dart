import '../../catalogo/domain/entidades_catalogo.dart';
import '../../catalogo/domain/precio.dart';
import '../../catalogo/domain/receta.dart';
import '../../pedidos/domain/estado_pedido.dart';

export '../../pedidos/domain/estado_pedido.dart' show PedidoVinculado;

/// Cotizaciones de la administradora [RF-09][RF-11][RN-01][RN-02].
///
/// El panel **no calcula nada**: todos los importes (subtotales, mano de
/// obra, valor estimado y precio final) llegan ya calculados del servidor y
/// aquí solo se guardan para mostrarlos.

/// Estados de una cotización: `PENDIENTE → ENVIADA → ACEPTADA | RECHAZADA`.
enum EstadoCotizacion {
  pendiente('PENDIENTE', 'Pendiente'),
  enviada('ENVIADA', 'Enviada'),
  aceptada('ACEPTADA', 'Aceptada'),
  rechazada('RECHAZADA', 'Rechazada');

  const EstadoCotizacion(this.api, this.etiqueta);

  /// Valor del contrato.
  final String api;

  /// Texto para la interfaz.
  final String etiqueta;

  static EstadoCotizacion desdeApi(Object? valor) => values.firstWhere(
    (e) => e.api == valor,
    orElse: () => throw FormatException('Estado no válido: $valor'),
  );
}

/// Complejidad del contrato (`BAJA|MEDIA|ALTA`) → [Complejidad].
Complejidad complejidadDesdeApi(Object? valor) => Complejidad.values.firstWhere(
  (c) => c.api == valor,
  orElse: () => throw FormatException('Complejidad no válida: $valor'),
);

/// Cliente que pidió la cotización.
class ClienteCotizacion {
  const ClienteCotizacion({
    required this.id,
    required this.nombre,
    required this.email,
  });

  final String id;
  final String nombre;
  final String email;
}

/// Fila de la lista `GET /admin/cotizaciones`.
class CotizacionResumen {
  const CotizacionResumen({
    required this.id,
    required this.cliente,
    required this.servicioId,
    required this.servicioNombre,
    required this.complejidad,
    required this.cantidad,
    required this.estado,
    required this.esEstimada,
    required this.valorEstimado,
    required this.precioFinal,
    required this.creadaEn,
    this.enviadaEn,
    this.respondidaEn,
    this.pedido,
  });

  final String id;
  final ClienteCotizacion cliente;
  final String servicioId;
  final String servicioNombre;
  final Complejidad complejidad;
  final int cantidad;
  final EstadoCotizacion estado;

  /// RN-01: `true` mientras la administradora no confirme el precio final.
  final bool esEstimada;
  final Precio valorEstimado;
  final Precio? precioFinal;
  final DateTime creadaEn;
  final DateTime? enviadaEn;
  final DateTime? respondidaEn;

  /// Pedido en el que se convirtió (4.2), o `null`.
  final PedidoVinculado? pedido;

  /// Solo una cotización PENDIENTE se puede enviar (RF-11).
  bool get sePuedeEnviar => estado == EstadoCotizacion.pendiente;

  /// RF-12: solo una cotización ACEPTADA y sin pedido se convierte.
  bool get sePuedeConvertir =>
      estado == EstadoCotizacion.aceptada && pedido == null;

  /// RN-02: precio que quedará en el pedido, tal como lo guarda el
  /// servidor (precio final confirmado o, si no hay, el estimado aceptado).
  Precio get precioAcordado => precioFinal ?? valorEstimado;
}

/// Línea de material copiada al cotizar (RN-02): cantidad total, precio
/// unitario de ese momento y subtotal, todo calculado por el servidor.
class LineaMaterialCotizada {
  const LineaMaterialCotizada({
    required this.materialId,
    required this.nombre,
    required this.unidad,
    required this.cantidad,
    required this.precioUnitario,
    required this.subtotal,
  });

  final String materialId;
  final String nombre;
  final String unidad;

  /// Decimal tal como lo envía el servidor (`"6.00"`).
  final String cantidad;
  final Precio precioUnitario;
  final Precio subtotal;
}

/// Desglose completo que solo ve la administradora (RF-09, RN-02).
class DesgloseCotizacion {
  const DesgloseCotizacion({
    required this.materiales,
    required this.subtotalMateriales,
    required this.horasManoObra,
    required this.costoManoObraHora,
    required this.costoManoObra,
    required this.factorComplejidad,
    required this.valorEstimado,
    required this.configuracionPreciosId,
    required this.vigenteDesde,
  });

  final List<LineaMaterialCotizada> materiales;
  final Precio subtotalMateriales;

  /// Horas de mano de obra por unidad (copia de la receta, `"5.00"`).
  final String horasManoObra;
  final Precio costoManoObraHora;
  final Precio costoManoObra;

  /// Factor de complejidad usado (`"1.25"`).
  final String factorComplejidad;
  final Precio valorEstimado;

  /// Versión de la configuración de precios usada al cotizar.
  final String configuracionPreciosId;
  final DateTime vigenteDesde;
}

/// Detalle `GET /admin/cotizaciones/:id`.
class CotizacionDetalle extends CotizacionResumen {
  const CotizacionDetalle({
    required super.id,
    required super.cliente,
    required super.servicioId,
    required super.servicioNombre,
    required super.complejidad,
    required super.cantidad,
    required super.estado,
    required super.esEstimada,
    required super.valorEstimado,
    required super.precioFinal,
    required super.creadaEn,
    required this.detallesDiseno,
    required this.desglose,
    super.enviadaEn,
    super.respondidaEn,
    super.pedido,
    this.anchoCm,
    this.altoCm,
    this.observacionesAdmin,
  });

  final String? anchoCm;
  final String? altoCm;
  final String detallesDiseno;
  final String? observacionesAdmin;
  final DesgloseCotizacion desglose;
}

/// Cuerpo de `PATCH /admin/cotizaciones/:id/enviar`.
class DatosEnvio {
  const DatosEnvio({required this.precioFinal, this.observaciones});

  final Precio precioFinal;

  /// Vacío o solo espacios → no se envía.
  final String? observaciones;

  Map<String, Object?> aJson() {
    final texto = observaciones?.trim() ?? '';
    return {
      'precioFinal': precioFinal.textoApi,
      if (texto.isNotEmpty) 'observacionesAdmin': texto,
    };
  }
}

/// Validaciones del diálogo de envío, iguales a las del servidor.
abstract final class ValidacionesEnvio {
  /// Límite de `observacionesAdmin` en el backend (OBSERVACIONES_MAX).
  static const maximoObservaciones = 1000;

  static String? precioFinal(String? texto) {
    final valor = (texto ?? '').trim();
    if (valor.isEmpty) {
      return 'Escribe el precio final.';
    }
    final error = Precio.validar(valor);
    return error?.replaceFirst('El precio', 'El precio final');
  }

  static String? observaciones(String? texto) =>
      (texto ?? '').trim().length > maximoObservaciones
      ? 'Las observaciones no pueden superar $maximoObservaciones caracteres.'
      : null;
}

/// Contrato de las cotizaciones de la administradora.
abstract interface class CotizacionesRepository {
  Future<Paginado<CotizacionResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoCotizacion? estado,
  });

  Future<CotizacionDetalle> obtener(String id);

  /// 200 con el detalle actualizado; 409 si ya no está PENDIENTE; 400 por
  /// campo (`precioFinal`, `observacionesAdmin`).
  Future<CotizacionDetalle> enviar(String id, DatosEnvio datos);
}
