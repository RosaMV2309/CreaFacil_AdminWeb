import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../agenda/domain/agenda.dart';
import '../../agenda/presentation/widgets/aviso_agenda.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../domain/pago.dart';
import 'pagos_providers.dart';
import 'widgets/comunes_pagos.dart';
import 'widgets/dialogo_revisar_pago.dart';

/// Pestaña «Por revisar» [RF-13][RN-05][RNF-05]: bandeja de pagos con
/// filtros por estado y tipo, paginación y revisión de comprobantes.
class BandejaPagosTab extends ConsumerStatefulWidget {
  const BandejaPagosTab({super.key});

  static const claveEstado = ValueKey('bandeja-estado');
  static const claveTipo = ValueKey('bandeja-tipo');
  static const claveTabla = ValueKey('bandeja-tabla');
  static const claveActualizar = ValueKey('bandeja-actualizar');
  static const claveAviso = ValueKey('bandeja-aviso');
  static const claveAvisoAgenda = ValueKey('bandeja-aviso-agenda');

  static ValueKey<String> claveFila(String id) => ValueKey('pago-fila-$id');
  static ValueKey<String> claveRevisar(String id) =>
      ValueKey('pago-revisar-$id');
  static ValueKey<String> claveVerPedido(String id) =>
      ValueKey('pago-pedido-$id');

  @override
  ConsumerState<BandejaPagosTab> createState() => _BandejaPagosTabState();
}

class _BandejaPagosTabState extends ConsumerState<BandejaPagosTab> {
  AvisoCatalogo? _aviso;

  /// Cruces de agenda al confirmar un anticipo (RN-04: solo aviso).
  AvisoAgenda? _avisoAgenda;

  Future<void> _revisar(PagoBandeja pago) async {
    setState(() {
      _aviso = null;
      _avisoAgenda = null;
    });
    final r = await DialogoRevisarPago.abrir(context, pago);
    if (r == null || !mounted) {
      return;
    }
    recargarPagos(ref, pedidoId: pago.pedidoId);
    setState(() {
      _aviso = avisoRevision(r);
      _avisoAgenda = switch (r) {
        AccionRealizada(:final valor) => valor.avisoAgenda,
        AccionRechazada() => null,
      };
    });
  }

  /// Abre una sola vez el pago que pidió un aviso [RF-20], cuando la bandeja
  /// ya cargó. Si no está en la página (ya revisado), solo se muestra la lista.
  void _abrirPagoPedido() {
    final id = ref.read(pagoPorAbrirProvider);
    final pagina = ref.read(bandejaPagosProvider);
    if (id == null || pagina.isLoading || !pagina.hasValue) {
      if (id != null && pagina.hasError && !pagina.isLoading) {
        ref.read(pagoPorAbrirProvider.notifier).consumir();
      }
      return;
    }
    ref.read(pagoPorAbrirProvider.notifier).consumir();
    final pago = pagina.value!.datos.where((p) => p.id == id).firstOrNull;
    if (pago != null) {
      unawaited(_revisar(pago));
    }
  }

  void _programarApertura() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _abrirPagoPedido();
        }
      });

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    ref
      ..listen(pagoPorAbrirProvider, (_, id) {
        if (id != null) _programarApertura();
      })
      ..listen(bandejaPagosProvider, (_, _) => _programarApertura());
    if (ref.read(pagoPorAbrirProvider) != null) {
      _programarApertura();
    }
    final estado = ref.watch(bandejaPagosProvider);
    final filtro = ref.watch(filtroPagosProvider);
    final filtroNotifier = ref.read(filtroPagosProvider.notifier);
    final controlador = ref.read(bandejaPagosProvider.notifier);
    final pagina = estado.value;
    final error = estado.error;

    final selectorEstado = CfSelect<EstadoPago?>(
      key: BandejaPagosTab.claveEstado,
      label: 'Estado',
      prefixIcon: Icons.filter_list_rounded,
      valor: filtro.estado,
      opciones: [
        const CfOpcion(null, 'Todos'),
        for (final e in EstadoPago.values) CfOpcion(e, e.etiqueta),
      ],
      onChanged: filtroNotifier.filtrarPorEstado,
    );
    final selectorTipo = CfSelect<TipoPago?>(
      key: BandejaPagosTab.claveTipo,
      label: 'Tipo',
      prefixIcon: Icons.category_outlined,
      valor: filtro.tipo,
      opciones: [
        const CfOpcion(null, 'Todos los tipos'),
        for (final t in TipoPago.values) CfOpcion(t, t.etiqueta),
      ],
      onChanged: filtroNotifier.filtrarPorTipo,
    );

    return PaginaCatalogo(
      children: [
        EncabezadoCatalogo(
          titulo: 'Pagos por revisar',
          descripcion:
              'Comprobantes de transferencia enviados por los clientes y '
              'pagos registrados. El sistema no cobra: solo registra y '
              'verifica pagos hechos fuera de la app.',
          accion: CfButton(
            key: BandejaPagosTab.claveActualizar,
            label: 'Actualizar',
            icon: Icons.refresh_rounded,
            variant: CfButtonVariant.outlined,
            onPressed: estado.isLoading ? null : controlador.recargar,
          ),
        ),
        SizedBox(height: tokens.espacioLg),
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: BandejaPagosTab.claveAviso,
            onClose: () => setState(() => _aviso = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        if (_avisoAgenda case final aviso? when aviso.tieneCruces) ...[
          AvisoAgendaMensaje(
            key: BandejaPagosTab.claveAvisoAgenda,
            aviso: aviso,
            onClose: () => setState(() => _avisoAgenda = null),
          ),
          SizedBox(height: tokens.espacioLg),
        ],
        LayoutBuilder(
          builder: (context, r) => r.maxWidth < 600
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    selectorEstado,
                    SizedBox(height: tokens.espacioMd),
                    selectorTipo,
                  ],
                )
              : Row(
                  children: [
                    SizedBox(width: 240, child: selectorEstado),
                    SizedBox(width: tokens.espacioMd),
                    SizedBox(width: 240, child: selectorTipo),
                  ],
                ),
        ),
        SizedBox(height: tokens.espacioLg),
        CfDataTable<PagoBandeja>(
          key: BandejaPagosTab.claveTabla,
          etiqueta: 'Tabla de pagos',
          filas: pagina?.datos ?? const [],
          cargando: estado.isLoading,
          anchoMinimoTabla: 900,
          anchoAcciones: 112,
          error: error == null
              ? null
              : (error is ApiException
                    ? error.mensaje
                    : 'No se pudo cargar la bandeja de pagos.'),
          onReintentar: controlador.recargar,
          tituloVacio: filtro.porRevisar
              ? 'No hay pagos por revisar'
              : 'No hay pagos con estos filtros',
          mensajeVacio: filtro.porRevisar
              ? 'Cuando un cliente envíe un comprobante, aparecerá aquí.'
              : 'Cambia el estado o el tipo.',
          claveFila: (p) => BandejaPagosTab.claveFila(p.id),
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
              titulo: 'Fecha del pago',
              flex: 2,
              celda: (p) => Text(Dia.formato(p.fechaPago)),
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
              titulo: 'Pedido',
              flex: 2,
              celda: (p) => Text(
                '${p.estadoPedido.etiqueta} · '
                '${p.precioAcordado.formateado}',
              ),
            ),
            CfColumna(titulo: 'Tipo', celda: (p) => Text(p.tipo.etiqueta)),
            CfColumna(
              titulo: 'Método',
              flex: 2,
              celda: (p) => Text(p.metodo.etiqueta),
            ),
            CfColumna(
              titulo: 'Monto declarado',
              flex: 2,
              numerica: true,
              celda: (p) => Text(p.monto.formateado),
            ),
            CfColumna(
              titulo: 'Referencia',
              flex: 2,
              celda: (p) => Text(p.referencia ?? '—'),
            ),
            CfColumna(
              titulo: 'Estado',
              flex: 2,
              celda: (p) => etiquetaEstadoPago(p.estado),
            ),
          ],
          acciones: (p) => [
            CfAccionFila(
              clave: BandejaPagosTab.claveRevisar(p.id),
              etiqueta: p.porRevisar ? 'Revisar' : 'Ver pago',
              icono: p.porRevisar
                  ? Icons.fact_check_outlined
                  : Icons.visibility_outlined,
              onPressed: () => _revisar(p),
            ),
            CfAccionFila(
              clave: BandejaPagosTab.claveVerPedido(p.id),
              etiqueta: 'Ver pedido',
              icono: Icons.assignment_outlined,
              onPressed: () => context.go(Rutas.pedido(p.pedidoId)),
            ),
          ],
        ),
      ],
    );
  }
}
