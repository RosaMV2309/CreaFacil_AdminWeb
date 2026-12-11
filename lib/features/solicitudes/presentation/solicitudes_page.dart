import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import '../domain/solicitud.dart';
import 'solicitudes_providers.dart';

/// Sección «Solicitudes» del panel [RF-21][RNF-05]: solicitudes de todos
/// los clientes con filtro por estado y paginación.
class SolicitudesPage extends ConsumerWidget {
  const SolicitudesPage({super.key});

  static const claveFiltro = ValueKey('solicitudes-filtro');
  static const claveTabla = ValueKey('solicitudes-tabla');
  static const claveActualizar = ValueKey('solicitudes-actualizar');

  static ValueKey<String> claveFila(String id) => ValueKey('solicitud-$id');
  static ValueKey<String> claveVer(String id) => ValueKey('solicitud-ver-$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final estado = ref.watch(solicitudesControllerProvider);
    final filtro = ref.watch(filtroSolicitudesProvider);
    final filtroNotifier = ref.read(filtroSolicitudesProvider.notifier);
    final controlador = ref.read(solicitudesControllerProvider.notifier);
    final pagina = estado.value;
    final error = estado.error;
    final sinFiltro = filtro.estado == null;

    return PaginaCatalogo(
      children: [
        EncabezadoCatalogo(
          titulo: 'Solicitudes',
          descripcion:
              'Solicitudes que envían los clientes con su descripción, '
              'imágenes de referencia y fecha deseada.',
          accion: CfButton(
            key: claveActualizar,
            label: 'Actualizar',
            icon: Icons.refresh_rounded,
            variant: CfButtonVariant.outlined,
            onPressed: estado.isLoading ? null : controlador.recargar,
          ),
        ),
        SizedBox(height: tokens.espacioXl),
        LayoutBuilder(
          builder: (context, r) => Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: r.maxWidth < 600 ? r.maxWidth : 260,
              child: CfSelect<EstadoCotizacion?>(
                key: claveFiltro,
                label: 'Estado',
                prefixIcon: Icons.filter_list_rounded,
                valor: filtro.estado,
                opciones: [
                  const CfOpcion(null, 'Todas'),
                  for (final e in EstadoCotizacion.values)
                    CfOpcion(e, e.etiqueta),
                ],
                onChanged: filtroNotifier.filtrarPorEstado,
              ),
            ),
          ),
        ),
        SizedBox(height: tokens.espacioLg),
        CfDataTable<SolicitudResumen>(
          key: claveTabla,
          etiqueta: 'Tabla de solicitudes',
          filas: pagina?.datos ?? const [],
          cargando: estado.isLoading,
          anchoMinimoTabla: 900,
          anchoAcciones: 64,
          error: error == null
              ? null
              : (error is ApiException
                    ? error.mensaje
                    : 'No se pudo cargar la lista de solicitudes.'),
          onReintentar: controlador.recargar,
          tituloVacio: sinFiltro
              ? 'Aún no hay solicitudes'
              : 'No hay solicitudes '
                    '${filtro.estado!.etiqueta.toLowerCase()}s',
          mensajeVacio: sinFiltro
              ? 'Aparecerán aquí cuando los clientes envíen una solicitud '
                    'desde la app.'
              : 'Elige otro estado en el filtro.',
          claveFila: (s) => claveFila(s.id),
          paginacion: pagina == null
              ? null
              : CfPaginacion(
                  pagina: pagina.pagina,
                  totalPaginas: pagina.totalPaginas,
                  total: pagina.total,
                  onCambiar: filtroNotifier.irAPagina,
                ),
          columnas: [
            CfColumna(
              titulo: 'Fecha',
              flex: 2,
              celda: (s) => Text(FormatoCotizacion.fecha(s.creadaEn)),
            ),
            CfColumna(
              titulo: 'Cliente',
              flex: 3,
              celda: (s) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.cliente.nombre,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    s.cliente.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textos.bodySmall,
                  ),
                ],
              ),
            ),
            CfColumna(
              titulo: 'Servicio',
              flex: 3,
              celda: (s) => Text(s.nombreServicio),
            ),
            CfColumna(
              titulo: 'Fecha deseada',
              flex: 2,
              celda: (s) => Text(Dia.formato(s.fechaDeseada)),
            ),
            CfColumna(
              titulo: 'Estado',
              flex: 2,
              celda: (s) => etiquetaEstadoCotizacion(s.estado),
            ),
            CfColumna(
              titulo: 'Valor',
              flex: 2,
              numerica: true,
              celda: (s) => Text(
                s.cotizacion == null
                    ? '—'
                    : s.cotizacion!.valorMostrado.formateado,
              ),
            ),
            CfColumna(
              titulo: 'Origen',
              flex: 2,
              celda: (s) => Text(s.origen?.etiqueta ?? 'Sin cotización'),
            ),
          ],
          acciones: (s) => [
            CfAccionFila(
              clave: claveVer(s.id),
              etiqueta: 'Ver detalle',
              icono: Icons.visibility_outlined,
              onPressed: () => context.go(Rutas.solicitud(s.id)),
            ),
          ],
        ),
      ],
    );
  }
}
