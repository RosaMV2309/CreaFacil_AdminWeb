import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../domain/pedido.dart';
import 'pedidos_providers.dart';
import 'widgets/comunes_pedidos.dart';

/// Sección «Pedidos» del panel [RF-13][RF-14][RNF-05]: todos los pedidos,
/// ordenados por el servidor por fecha de entrega, con filtros por estado y
/// rango de entrega y paginación.
class PedidosPage extends ConsumerStatefulWidget {
  const PedidosPage({super.key});

  static const claveFiltro = ValueKey('pedidos-filtro');
  static const claveDesde = ValueKey('pedidos-desde');
  static const claveHasta = ValueKey('pedidos-hasta');
  static const claveAplicar = ValueKey('pedidos-aplicar-fechas');
  static const claveLimpiar = ValueKey('pedidos-limpiar-fechas');
  static const claveTabla = ValueKey('pedidos-tabla');
  static const claveActualizar = ValueKey('pedidos-actualizar');

  static ValueKey<String> claveFila(String id) => ValueKey('pedido-$id');
  static ValueKey<String> claveVer(String id) => ValueKey('pedido-ver-$id');

  @override
  ConsumerState<PedidosPage> createState() => _PedidosPageState();
}

class _PedidosPageState extends ConsumerState<PedidosPage> {
  final _formulario = GlobalKey<FormState>();
  late final _desde = TextEditingController(
    text: _texto(ref.read(filtroPedidosProvider).entregaDesde),
  );
  late final _hasta = TextEditingController(
    text: _texto(ref.read(filtroPedidosProvider).entregaHasta),
  );

  static String _texto(DateTime? d) => d == null ? '' : Dia.formato(d);

  @override
  void dispose() {
    _desde.dispose();
    _hasta.dispose();
    super.dispose();
  }

  String? _validarFormato(String? t) =>
      (t ?? '').trim().isNotEmpty && Dia.leer(t!) == null
      ? 'Usa el formato dd/mm/aaaa.'
      : null;

  void _aplicarFechas() {
    if (!(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    ref
        .read(filtroPedidosProvider.notifier)
        .filtrarPorEntrega(Dia.leer(_desde.text), Dia.leer(_hasta.text));
  }

  void _limpiarFechas() {
    _desde.clear();
    _hasta.clear();
    _formulario.currentState?.reset();
    ref.read(filtroPedidosProvider.notifier).filtrarPorEntrega(null, null);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final estado = ref.watch(pedidosControllerProvider);
    final filtro = ref.watch(filtroPedidosProvider);
    final filtroNotifier = ref.read(filtroPedidosProvider.notifier);
    final controlador = ref.read(pedidosControllerProvider.notifier);
    final pagina = estado.value;
    final error = estado.error;
    final primera = DateTime(2020);

    final selector = CfSelect<EstadoPedido?>(
      key: PedidosPage.claveFiltro,
      label: 'Estado',
      prefixIcon: Icons.filter_list_rounded,
      valor: filtro.estado,
      opciones: [
        const CfOpcion(null, 'Todos'),
        for (final e in EstadoPedido.values) CfOpcion(e, e.etiqueta),
      ],
      onChanged: filtroNotifier.filtrarPorEstado,
    );
    final desde = CampoFecha(
      key: PedidosPage.claveDesde,
      label: 'Entrega desde',
      controller: _desde,
      primera: primera,
      validator: _validarFormato,
    );
    final hasta = CampoFecha(
      key: PedidosPage.claveHasta,
      label: 'Entrega hasta',
      controller: _hasta,
      primera: primera,
      validator: (t) {
        final formato = _validarFormato(t);
        if (formato != null) {
          return formato;
        }
        final d = Dia.leer(_desde.text);
        final h = Dia.leer(t ?? '');
        return d != null && h != null && h.isBefore(d)
            ? '«Hasta» no puede ser anterior a «desde».'
            : null;
      },
    );
    final botones = Wrap(
      spacing: tokens.espacioSm,
      runSpacing: tokens.espacioSm,
      children: [
        CfButton(
          key: PedidosPage.claveAplicar,
          label: 'Filtrar por entrega',
          icon: Icons.event_available_rounded,
          variant: CfButtonVariant.secondary,
          onPressed: _aplicarFechas,
        ),
        CfButton(
          key: PedidosPage.claveLimpiar,
          label: 'Quitar fechas',
          variant: CfButtonVariant.text,
          onPressed: filtro.entregaDesde == null && filtro.entregaHasta == null
              ? null
              : _limpiarFechas,
        ),
      ],
    );

    return PaginaCatalogo(
      children: [
        EncabezadoCatalogo(
          titulo: 'Pedidos',
          descripcion:
              'Pedidos confirmados, ordenados por fecha de entrega. El precio '
              'acordado queda fijo al crear el pedido (RN-02).',
          accion: CfButton(
            key: PedidosPage.claveActualizar,
            label: 'Actualizar',
            icon: Icons.refresh_rounded,
            variant: CfButtonVariant.outlined,
            onPressed: estado.isLoading ? null : controlador.recargar,
          ),
        ),
        SizedBox(height: tokens.espacioXl),
        Form(
          key: _formulario,
          child: LayoutBuilder(
            builder: (context, r) {
              if (r.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    selector,
                    SizedBox(height: tokens.espacioMd),
                    desde,
                    SizedBox(height: tokens.espacioMd),
                    hasta,
                    SizedBox(height: tokens.espacioSm),
                    botones,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 220, child: selector),
                      SizedBox(width: tokens.espacioMd),
                      Expanded(child: desde),
                      SizedBox(width: tokens.espacioMd),
                      Expanded(child: hasta),
                    ],
                  ),
                  botones,
                ],
              );
            },
          ),
        ),
        SizedBox(height: tokens.espacioLg),
        CfDataTable<PedidoResumen>(
          key: PedidosPage.claveTabla,
          etiqueta: 'Tabla de pedidos',
          filas: pagina?.datos ?? const [],
          cargando: estado.isLoading,
          anchoMinimoTabla: 840,
          anchoAcciones: 64,
          error: error == null
              ? null
              : (error is ApiException
                    ? error.mensaje
                    : 'No se pudo cargar la lista de pedidos.'),
          onReintentar: controlador.recargar,
          tituloVacio: filtro.sinFiltros
              ? 'Aún no hay pedidos'
              : 'No hay pedidos con estos filtros',
          mensajeVacio: filtro.sinFiltros
              ? 'Convierte en pedido una cotización aceptada desde '
                    'Cotizaciones o Solicitudes.'
              : 'Cambia el estado o el rango de fechas.',
          claveFila: (p) => PedidosPage.claveFila(p.id),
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
              titulo: 'Entrega prevista',
              flex: 2,
              celda: (p) => Text(Dia.formato(p.fechaEntregaPrevista)),
            ),
            CfColumna(
              titulo: 'Cliente',
              flex: 3,
              celda: (p) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.cliente.nombre,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    p.cliente.email,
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
              celda: (p) => Text(p.nombreServicio),
            ),
            CfColumna(
              titulo: 'Inicio',
              flex: 2,
              celda: (p) => Text(Dia.formato(p.fechaInicio)),
            ),
            CfColumna(
              titulo: 'Precio acordado',
              flex: 2,
              numerica: true,
              celda: (p) => Text(p.precioAcordado.formateado),
            ),
            CfColumna(
              titulo: 'Estado',
              flex: 2,
              celda: (p) => etiquetaEstadoPedido(p.estado),
            ),
          ],
          acciones: (p) => [
            CfAccionFila(
              clave: PedidosPage.claveVer(p.id),
              etiqueta: 'Ver detalle',
              icono: Icons.visibility_outlined,
              onPressed: () => context.go(Rutas.pedido(p.id)),
            ),
          ],
        ),
      ],
    );
  }
}
