import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../domain/cotizacion.dart';
import 'cotizaciones_providers.dart';
import 'widgets/comunes_cotizaciones.dart';

/// Sección «Cotizaciones» del panel [RF-09][RNF-05]: todas las cotizaciones
/// de los clientes con filtro por estado y paginación. Los importes son los
/// que calculó y guardó el servidor (RN-01, RN-02).
class CotizacionesPage extends ConsumerWidget {
  const CotizacionesPage({super.key});

  static const claveFiltro = ValueKey('cotizaciones-filtro');
  static const claveTabla = ValueKey('cotizaciones-tabla');
  static const claveActualizar = ValueKey('cotizaciones-actualizar');

  static ValueKey<String> claveFila(String id) => ValueKey('cotizacion-$id');
  static ValueKey<String> claveVer(String id) => ValueKey('cotizacion-ver-$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final estado = ref.watch(cotizacionesControllerProvider);
    final filtro = ref.watch(filtroCotizacionesProvider);
    final filtroNotifier = ref.read(filtroCotizacionesProvider.notifier);
    final controlador = ref.read(cotizacionesControllerProvider.notifier);
    final pagina = estado.value;
    final error = estado.error;
    final sinFiltro = filtro.estado == FiltroEstadoCotizacion.todas;

    final selector = CfSelect<FiltroEstadoCotizacion>(
      key: claveFiltro,
      label: 'Estado',
      prefixIcon: Icons.filter_list_rounded,
      valor: filtro.estado,
      opciones: [
        for (final f in FiltroEstadoCotizacion.values) CfOpcion(f, f.etiqueta),
      ],
      onChanged: filtroNotifier.filtrarPorEstado,
    );

    return PaginaCatalogo(
      children: [
        EncabezadoCatalogo(
          titulo: 'Cotizaciones',
          descripcion:
              'Cotizaciones estimadas que piden los clientes. Revisa el '
              'desglose y envíalas con el precio final; los importes los '
              'calcula el servidor.',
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
          builder: (context, restricciones) => Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: restricciones.maxWidth < 600
                  ? restricciones.maxWidth
                  : 260,
              child: selector,
            ),
          ),
        ),
        SizedBox(height: tokens.espacioLg),
        CfDataTable<CotizacionResumen>(
          key: claveTabla,
          etiqueta: 'Tabla de cotizaciones',
          filas: pagina?.datos ?? const [],
          cargando: estado.isLoading,
          anchoMinimoTabla: 840,
          anchoAcciones: 64,
          error: error == null
              ? null
              : (error is ApiException
                    ? error.mensaje
                    : 'No se pudo cargar la lista de cotizaciones.'),
          onReintentar: controlador.recargar,
          tituloVacio: sinFiltro
              ? 'Aún no hay cotizaciones'
              : 'No hay cotizaciones '
                    '${filtro.estado.etiqueta.toLowerCase()}s',
          mensajeVacio: sinFiltro
              ? 'Aparecerán aquí cuando los clientes pidan una cotización '
                    'desde la app.'
              : 'Elige otro estado en el filtro.',
          claveFila: (c) => claveFila(c.id),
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
              celda: (c) => Text(FormatoCotizacion.fecha(c.creadaEn)),
            ),
            CfColumna(
              titulo: 'Cliente',
              flex: 3,
              celda: (c) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.cliente.nombre,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    c.cliente.email,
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
              celda: (c) => Text(c.servicioNombre),
            ),
            CfColumna(
              titulo: 'Complejidad',
              flex: 2,
              celda: (c) => Text(c.complejidad.etiqueta),
            ),
            CfColumna(
              titulo: 'Cantidad',
              numerica: true,
              celda: (c) => Text('${c.cantidad}'),
            ),
            CfColumna(
              titulo: 'Estimado',
              flex: 2,
              numerica: true,
              celda: (c) => Text(c.valorEstimado.formateado),
            ),
            CfColumna(
              titulo: 'Precio final',
              flex: 2,
              numerica: true,
              celda: (c) => Text(FormatoCotizacion.precio(c.precioFinal)),
            ),
            CfColumna(
              titulo: 'Estado',
              flex: 2,
              celda: (c) => etiquetaEstadoCotizacion(c.estado),
            ),
          ],
          acciones: (c) => [
            CfAccionFila(
              clave: claveVer(c.id),
              etiqueta: 'Ver detalle',
              icono: Icons.visibility_outlined,
              onPressed: () => context.go(Rutas.cotizacion(c.id)),
            ),
          ],
        ),
      ],
    );
  }
}
