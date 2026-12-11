import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/domain/entidades_catalogo.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/catalogo/domain/receta.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/cotizaciones_providers.dart';
import 'package:flutter_riverpod/misc.dart';

Precio _p(String texto) => Precio.intentar(texto)!;

/// Cotización de prueba con desglose (valores como los devolvería el
/// servidor; el panel no los calcula).
CotizacionDetalle cotizacionPrueba({
  String id = 'c1',
  EstadoCotizacion estado = EstadoCotizacion.pendiente,
  String cliente = 'Ana Cliente',
  String servicio = 'Piñata personalizada',
  String estimado = '38.63',
  String? precioFinal,
  int cantidad = 1,
  String? anchoCm = '60.00',
  String? altoCm = '40.00',
  String? observaciones,
  DateTime? creadaEn,
  PedidoVinculado? pedido,
}) => CotizacionDetalle(
  id: id,
  cliente: ClienteCotizacion(
    id: 'u-$id',
    nombre: cliente,
    email: 'ana-$id@correo.test',
  ),
  servicioId: 's1',
  servicioNombre: servicio,
  complejidad: Complejidad.media,
  cantidad: cantidad,
  estado: estado,
  esEstimada: precioFinal == null,
  valorEstimado: _p(estimado),
  precioFinal: precioFinal == null ? null : _p(precioFinal),
  creadaEn: creadaEn ?? DateTime(2026, 12, 8, 10, 30),
  enviadaEn: estado == EstadoCotizacion.pendiente
      ? null
      : DateTime(2026, 12, 8, 12),
  respondidaEn:
      estado == EstadoCotizacion.aceptada ||
          estado == EstadoCotizacion.rechazada
      ? DateTime(2026, 12, 9, 9, 15)
      : null,
  anchoCm: anchoCm,
  altoCm: altoCm,
  detallesDiseno: 'Piñata de unicornio con colores pastel',
  observacionesAdmin: observaciones,
  pedido: pedido,
  desglose: DesgloseCotizacion(
    materiales: [
      LineaMaterialCotizada(
        materialId: 'm1',
        nombre: 'Silicona en barra',
        unidad: 'unidad',
        cantidad: '6.00',
        precioUnitario: _p('0.25'),
        subtotal: _p('1.50'),
      ),
      LineaMaterialCotizada(
        materialId: 'm2',
        nombre: 'Cartulina',
        unidad: 'pliego',
        cantidad: '4.00',
        precioUnitario: _p('0.60'),
        subtotal: _p('2.40'),
      ),
    ],
    subtotalMateriales: _p('5.90'),
    horasManoObra: '5.00',
    costoManoObraHora: _p('5.00'),
    costoManoObra: _p('25.00'),
    factorComplejidad: '1.25',
    valorEstimado: _p(estimado),
    configuracionPreciosId: 'v1',
    vigenteDesde: DateTime(2026, 12, 1, 9),
  ),
);

/// Repositorio en memoria que imita a `/admin/cotizaciones`: filtra por
/// estado, pagina y solo envía desde PENDIENTE (si no, 409 como el servidor).
class RepositorioCotizacionesFalso implements CotizacionesRepository {
  RepositorioCotizacionesFalso([List<CotizacionDetalle>? cotizaciones])
    : cotizaciones = [...?cotizaciones];

  final List<CotizacionDetalle> cotizaciones;
  ApiException? errorListar;
  ApiException? errorObtener;
  ApiException? errorEnviar;

  /// Si se indica, se aplica a la cotización justo antes de enviar (simula
  /// que otra sesión la envió antes → 409).
  EstadoCotizacion? estadoAntesDeEnviar;
  final llamadas = <String>[];
  final enviados = <Map<String, Object?>>[];

  @override
  Future<Paginado<CotizacionResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoCotizacion? estado,
  }) async {
    llamadas.add('listar:$pagina:${estado?.api ?? 'todas'}');
    if (errorListar != null) throw errorListar!;
    final filtradas = [
      for (final c in cotizaciones)
        if (estado == null || c.estado == estado) c,
    ];
    final total = filtradas.length;
    return Paginado(
      datos: filtradas.skip((pagina - 1) * porPagina).take(porPagina).toList(),
      pagina: pagina,
      porPagina: porPagina,
      total: total,
      totalPaginas: (total / porPagina).ceil(),
    );
  }

  @override
  Future<CotizacionDetalle> obtener(String id) async {
    llamadas.add('obtener:$id');
    if (errorObtener != null) throw errorObtener!;
    return cotizaciones.firstWhere(
      (c) => c.id == id,
      orElse: () => throw const ApiException(
        tipo: TipoErrorApi.noEncontrado,
        codigo: 'NO_ENCONTRADO',
        mensaje: 'La cotización no existe.',
        estadoHttp: 404,
      ),
    );
  }

  @override
  Future<CotizacionDetalle> enviar(String id, DatosEnvio datos) async {
    llamadas.add('enviar:$id');
    enviados.add(datos.aJson());
    if (errorEnviar != null) throw errorEnviar!;
    final i = cotizaciones.indexWhere((c) => c.id == id);
    var actual = cotizaciones[i];
    if (estadoAntesDeEnviar != null) {
      actual = _con(actual, estado: estadoAntesDeEnviar!);
      cotizaciones[i] = actual;
    }
    if (actual.estado != EstadoCotizacion.pendiente) {
      throw ApiException(
        tipo: TipoErrorApi.desconocido,
        codigo: 'CONFLICTO',
        mensaje:
            'Solo se puede enviar una cotización pendiente. Esta cotización '
            'está ${actual.estado.etiqueta.toLowerCase()}.',
        estadoHttp: 409,
      );
    }
    final json = datos.aJson();
    final enviada = _con(
      actual,
      estado: EstadoCotizacion.enviada,
      precioFinal: datos.precioFinal,
      observaciones: json['observacionesAdmin'] as String?,
    );
    cotizaciones[i] = enviada;
    return enviada;
  }

  /// Copia de [c] con otro estado o pedido (para simular al servidor).
  static CotizacionDetalle copia(
    CotizacionDetalle c, {
    EstadoCotizacion? estado,
    PedidoVinculado? pedido,
  }) => CotizacionDetalle(
    id: c.id,
    cliente: c.cliente,
    servicioId: c.servicioId,
    servicioNombre: c.servicioNombre,
    complejidad: c.complejidad,
    cantidad: c.cantidad,
    estado: estado ?? c.estado,
    esEstimada: c.esEstimada,
    valorEstimado: c.valorEstimado,
    precioFinal: c.precioFinal,
    creadaEn: c.creadaEn,
    enviadaEn: c.enviadaEn,
    respondidaEn: c.respondidaEn,
    anchoCm: c.anchoCm,
    altoCm: c.altoCm,
    detallesDiseno: c.detallesDiseno,
    observacionesAdmin: c.observacionesAdmin,
    desglose: c.desglose,
    pedido: pedido ?? c.pedido,
  );

  static CotizacionDetalle _con(
    CotizacionDetalle c, {
    required EstadoCotizacion estado,
    Precio? precioFinal,
    String? observaciones,
  }) => CotizacionDetalle(
    id: c.id,
    cliente: c.cliente,
    servicioId: c.servicioId,
    servicioNombre: c.servicioNombre,
    complejidad: c.complejidad,
    cantidad: c.cantidad,
    estado: estado,
    esEstimada: precioFinal == null && c.esEstimada,
    valorEstimado: c.valorEstimado,
    precioFinal: precioFinal ?? c.precioFinal,
    creadaEn: c.creadaEn,
    enviadaEn: DateTime(2026, 12, 9, 11),
    respondidaEn: c.respondidaEn,
    anchoCm: c.anchoCm,
    altoCm: c.altoCm,
    detallesDiseno: c.detallesDiseno,
    observacionesAdmin: observaciones ?? c.observacionesAdmin,
    desglose: c.desglose,
    pedido: c.pedido,
  );
}

List<Override> cotizacionesSimuladas([RepositorioCotizacionesFalso? repo]) => [
  cotizacionesRepositoryProvider.overrideWithValue(
    repo ?? RepositorioCotizacionesFalso(),
  ),
];
