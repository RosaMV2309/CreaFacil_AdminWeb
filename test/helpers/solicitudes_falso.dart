import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/domain/entidades_catalogo.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:creafacil_admin/features/solicitudes/domain/solicitud.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitudes_providers.dart';
import 'package:flutter_riverpod/misc.dart';

import 'cotizaciones_falso.dart';
import 'pedidos_falso.dart';

/// Solicitud de prueba como la devolvería el servidor.
SolicitudDetalle solicitudPrueba({
  String id = 's1',
  String cliente = 'Ana Cliente',
  String? telefono = '0991234567',
  EstadoCotizacion? estado,
  CotizacionDetalle? cotizacion,
  OrigenCotizacion? origen,
  PedidoVinculado? pedido,
  List<ImagenSolicitud>? imagenes,
  bool conServicio = true,
}) {
  final imgs =
      imagenes ??
      [
        ImagenSolicitud(
          id: 'i1',
          orden: 0,
          url: 'https://img.test/1.jpg',
          caducaEn: DateTime(2100),
        ),
      ];
  return SolicitudDetalle(
    id: id,
    cliente: ClienteContacto(
      id: 'u-$id',
      nombre: cliente,
      email: 'cliente-$id@correo.test',
      telefono: telefono,
    ),
    servicio: conServicio
        ? const ServicioVinculado(id: 'srv1', nombre: 'Mural infantil')
        : null,
    descripcion: 'Mural de la selva para el cuarto de mi hijo',
    fechaDeseada: DateTime(2027, 1, 15),
    estado: estado ?? cotizacion?.estado ?? EstadoCotizacion.pendiente,
    totalImagenes: imgs.length,
    creadaEn: DateTime(2026, 12, 9, 16, 45),
    origen: origen ?? (cotizacion == null ? null : OrigenCotizacion.calculada),
    imagenes: imgs,
    pedido: pedido,
    cotizacionDetalle: cotizacion,
    cotizacion: cotizacion == null
        ? null
        : CotizacionBreve(
            id: cotizacion.id,
            estado: cotizacion.estado,
            esEstimada: cotizacion.esEstimada,
            valorEstimado: cotizacion.valorEstimado,
            precioFinal: cotizacion.precioFinal,
          ),
  );
}

/// Repositorio en memoria que imita a `/admin/solicitudes`.
class RepositorioSolicitudesFalso implements SolicitudesRepository {
  RepositorioSolicitudesFalso([List<SolicitudDetalle>? solicitudes])
    : solicitudes = [...?solicitudes];

  final List<SolicitudDetalle> solicitudes;
  ApiException? errorListar;
  ApiException? errorObtener;
  ApiException? errorResponder;

  /// Si se indica, se pone como cotización justo antes de responder
  /// (otra sesión respondió antes → 409).
  CotizacionDetalle? cotizacionAntesDeResponder;
  final llamadas = <String>[];
  final cuerpos = <Map<String, Object?>>[];

  @override
  Future<Paginado<SolicitudResumen>> listar({
    int pagina = 1,
    int porPagina = 20,
    EstadoCotizacion? estado,
  }) async {
    llamadas.add('listar:$pagina:${estado?.api ?? 'todas'}');
    if (errorListar != null) throw errorListar!;
    final filtradas = [
      for (final s in solicitudes)
        if (estado == null || s.estado == estado) s,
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
  Future<SolicitudDetalle> obtener(String id) async {
    llamadas.add('obtener:$id');
    if (errorObtener != null) throw errorObtener!;
    return solicitudes.firstWhere(
      (s) => s.id == id,
      orElse: () => throw const ApiException(
        tipo: TipoErrorApi.noEncontrado,
        codigo: 'NO_ENCONTRADO',
        mensaje: 'La solicitud no existe.',
        estadoHttp: 404,
      ),
    );
  }

  @override
  Future<SolicitudDetalle> responder(String id, DatosRespuesta datos) async {
    llamadas.add('responder:$id');
    cuerpos.add(datos.aJson());
    if (errorResponder != null) throw errorResponder!;
    final i = solicitudes.indexWhere((s) => s.id == id);
    var actual = solicitudes[i];
    if (cotizacionAntesDeResponder != null) {
      actual = solicitudPrueba(
        id: id,
        cotizacion: cotizacionAntesDeResponder,
        imagenes: actual.imagenes,
      );
      solicitudes[i] = actual;
    }
    if (actual.cotizacionDetalle != null) {
      throw conflicto(
        'Esta solicitud ya tiene una cotización: revísala y envíala desde '
        'Cotizaciones.',
      );
    }
    final nueva = solicitudPrueba(
      id: id,
      cliente: actual.cliente.nombre,
      telefono: actual.cliente.telefono,
      imagenes: actual.imagenes,
      origen: OrigenCotizacion.manual,
      cotizacion: cotizacionPrueba(
        id: 'c-$id',
        estado: EstadoCotizacion.enviada,
        estimado: datos.precioFinal.textoApi,
        precioFinal: datos.precioFinal.textoApi,
        observaciones: datos.aJson()['observacionesAdmin'] as String?,
      ),
    );
    solicitudes[i] = nueva;
    return nueva;
  }
}

List<Override> solicitudesSimuladas([RepositorioSolicitudesFalso? repo]) => [
  solicitudesRepositoryProvider.overrideWithValue(
    repo ?? RepositorioSolicitudesFalso(),
  ),
];
