import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/network/red.dart';
import '../../../core/router/rutas.dart';
import '../../../core/theme/app_colors.dart';
import '../../cotizaciones/domain/cotizacion.dart';
import '../../pagos/presentation/pagos_providers.dart';
import '../../solicitudes/presentation/solicitudes_providers.dart';
import '../domain/avisos.dart';
import 'avisos_providers.dart';

/// Campana de avisos de la barra superior del panel [RF-20][RNF-05]: insignia
/// con el total que calcula el servidor y panel desplegable con los
/// comprobantes por revisar y las solicitudes por responder.
class CampanaAvisos extends ConsumerStatefulWidget {
  const CampanaAvisos({required this.ubicacion, super.key});

  /// Ruta actual: al cambiar (navegar) se vuelven a pedir los avisos.
  final String ubicacion;

  static const claveBoton = ValueKey('avisos-campana');
  static const claveInsignia = ValueKey('avisos-insignia');
  static const clavePanel = ValueKey('avisos-panel');
  static const claveCargando = ValueKey('avisos-cargando');
  static const claveVacio = ValueKey('avisos-vacio');
  static const claveError = ValueKey('avisos-error');
  static const claveReintentar = ValueKey('avisos-reintentar');
  static const claveActualizar = ValueKey('avisos-actualizar');
  static const claveComprobantes = ValueKey('avisos-contador-comprobantes');
  static const claveSolicitudes = ValueKey('avisos-contador-solicitudes');
  static const claveIrPagos = ValueKey('avisos-ir-pagos');
  static const claveIrSolicitudes = ValueKey('avisos-ir-solicitudes');
  static const claveRestantes = ValueKey('avisos-restantes');

  static ValueKey<String> claveAviso(int i) => ValueKey('avisos-item-$i');

  /// «99+» a partir de 100.
  static String textoInsignia(int total) => total > 99 ? '99+' : '$total';

  @override
  ConsumerState<CampanaAvisos> createState() => _CampanaAvisosState();
}

class _CampanaAvisosState extends ConsumerState<CampanaAvisos> {
  final _menu = MenuController();

  @override
  void didUpdateWidget(CampanaAvisos anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.ubicacion != widget.ubicacion) {
      // Tras el cuadro: no se modifica un provider mientras se construye.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) recargarAvisos(ref);
      });
    }
  }

  void _alternar() {
    if (_menu.isOpen) {
      _menu.close();
      return;
    }
    recargarAvisos(ref);
    _menu.open();
  }

  void _cerrarEIr(void Function() navegar) {
    _menu.close();
    navegar();
  }

  void _irAPagos([String? pagoId]) => _cerrarEIr(() {
    ref.read(filtroPagosProvider.notifier).porRevisar();
    if (pagoId == null) {
      context.go(Rutas.pagos);
      return;
    }
    ref.read(pagoPorAbrirProvider.notifier).abrir(pagoId);
    context.go(Rutas.pagoPorRevisar(pagoId));
  });

  void _irASolicitudes() => _cerrarEIr(() {
    ref
        .read(filtroSolicitudesProvider.notifier)
        .filtrarPorEstado(EstadoCotizacion.pendiente);
    context.go(Rutas.solicitudes);
  });

  void _abrir(Aviso aviso) {
    final destino = aviso.destino;
    switch (destino?.tipo) {
      case TipoDestinoAviso.pago:
        _irAPagos(destino!.id);
      case TipoDestinoAviso.solicitud:
        _cerrarEIr(() => context.go(Rutas.solicitud(destino!.id)));
      case TipoDestinoAviso.otro || null:
        _menu.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(avisosProvider);
    final total = estado.value?.total ?? 0;
    final ancho = math.min(380.0, MediaQuery.sizeOf(context).width - 24);

    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.blanco),
        surfaceTintColor: const WidgetStatePropertyAll(AppColors.blanco),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.borde)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CfTokens.of(context).radioMd),
          ),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      menuChildren: [
        SizedBox(
          key: CampanaAvisos.clavePanel,
          width: ancho,
          child: _PanelAvisos(
            estado: estado,
            alAbrir: _abrir,
            alIrAPagos: _irAPagos,
            alIrASolicitudes: _irASolicitudes,
            alRecargar: () => recargarAvisos(ref),
          ),
        ),
      ],
      child: IconButton(
        key: CampanaAvisos.claveBoton,
        tooltip: total > 0 ? 'Avisos: $total pendientes' : 'Avisos',
        onPressed: _alternar,
        icon: Badge(
          isLabelVisible: total > 0,
          backgroundColor: AppColors.terciario,
          textColor: AppColors.texto,
          label: Text(
            CampanaAvisos.textoInsignia(total),
            key: CampanaAvisos.claveInsignia,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          child: Icon(
            total > 0
                ? Icons.notifications_active_outlined
                : Icons.notifications_none_rounded,
          ),
        ),
      ),
    );
  }
}

/// Contenido del panel: carga, error, vacío o la lista con los contadores.
class _PanelAvisos extends StatelessWidget {
  const _PanelAvisos({
    required this.estado,
    required this.alAbrir,
    required this.alIrAPagos,
    required this.alIrASolicitudes,
    required this.alRecargar,
  });

  final AsyncValue<ResumenAvisos> estado;
  final ValueChanged<Aviso> alAbrir;
  final VoidCallback alIrAPagos;
  final VoidCallback alIrASolicitudes;
  final VoidCallback alRecargar;

  static final _fecha = DateFormat('dd/MM/yyyy HH:mm');

  static String _plural(int n, String uno, String varios) =>
      '$n ${n == 1 ? uno : varios}';

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final resumen = estado.value;
    final error = estado.error;

    final Widget cuerpo;
    if (resumen == null && estado.isLoading) {
      cuerpo = Padding(
        padding: EdgeInsets.all(tokens.espacioLg),
        child: const Center(
          child: CfSpinner(
            key: CampanaAvisos.claveCargando,
            size: 28,
            label: 'Cargando avisos',
          ),
        ),
      );
    } else if (resumen == null) {
      cuerpo = Padding(
        padding: EdgeInsets.all(tokens.espacioMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CfMessage(
              key: CampanaAvisos.claveError,
              severity: CfMessageSeverity.error,
              text: error is ApiException
                  ? error.mensaje
                  : 'No se pudieron cargar los avisos.',
            ),
            SizedBox(height: tokens.espacioSm),
            Align(
              alignment: Alignment.centerRight,
              child: CfButton(
                key: CampanaAvisos.claveReintentar,
                label: 'Reintentar',
                icon: Icons.refresh_rounded,
                variant: CfButtonVariant.text,
                onPressed: alRecargar,
              ),
            ),
          ],
        ),
      );
    } else if (resumen.vacio) {
      cuerpo = const CfEmptyState(
        key: CampanaAvisos.claveVacio,
        icon: Icons.notifications_none_rounded,
        title: 'No hay avisos',
        message:
            'Cuando un cliente envíe un comprobante o una solicitud, '
            'aparecerá aquí.',
      );
    } else {
      cuerpo = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.espacioMd,
              vertical: tokens.espacioSm,
            ),
            child: Wrap(
              spacing: tokens.espacioSm,
              runSpacing: tokens.espacioSm,
              children: [
                CfTag(
                  key: CampanaAvisos.claveComprobantes,
                  icon: Icons.receipt_long_outlined,
                  severity: CfTagSeverity.warning,
                  label: _plural(
                    resumen.comprobantesPorRevisar,
                    'comprobante por revisar',
                    'comprobantes por revisar',
                  ),
                ),
                CfTag(
                  key: CampanaAvisos.claveSolicitudes,
                  icon: Icons.assignment_outlined,
                  severity: CfTagSeverity.info,
                  label: _plural(
                    resumen.solicitudesPendientes,
                    'solicitud por responder',
                    'solicitudes por responder',
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.borde),
          for (var i = 0; i < resumen.avisos.length; i++)
            _ElementoAviso(
              key: CampanaAvisos.claveAviso(i),
              aviso: resumen.avisos[i],
              fecha: _fecha.format(resumen.avisos[i].creadaEn.toLocal()),
              alPulsar: () => alAbrir(resumen.avisos[i]),
            ),
          if (resumen.restantes > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.espacioMd,
                tokens.espacioSm,
                tokens.espacioMd,
                0,
              ),
              child: Text(
                'Y ${_plural(resumen.restantes, 'aviso más', 'avisos más')}.',
                key: CampanaAvisos.claveRestantes,
                style: textos.bodySmall,
              ),
            ),
          Padding(
            padding: EdgeInsets.all(tokens.espacioSm),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: tokens.espacioXs,
              children: [
                if (resumen.comprobantesPorRevisar > 0)
                  CfButton(
                    key: CampanaAvisos.claveIrPagos,
                    label: 'Ver pagos',
                    icon: Icons.fact_check_outlined,
                    variant: CfButtonVariant.text,
                    onPressed: alIrAPagos,
                  ),
                if (resumen.solicitudesPendientes > 0)
                  CfButton(
                    key: CampanaAvisos.claveIrSolicitudes,
                    label: 'Ver solicitudes',
                    icon: Icons.assignment_outlined,
                    variant: CfButtonVariant.text,
                    onPressed: alIrASolicitudes,
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.espacioMd,
            tokens.espacioSm,
            tokens.espacioXs,
            tokens.espacioSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Avisos',
                  style: textos.titleMedium?.copyWith(
                    color: AppColors.complementario,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: CampanaAvisos.claveActualizar,
                tooltip: 'Actualizar avisos',
                color: AppColors.complementario,
                icon: const Icon(Icons.refresh_rounded),
                onPressed: estado.isLoading ? null : alRecargar,
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.borde),
        cuerpo,
      ],
    );
  }
}

class _ElementoAviso extends StatelessWidget {
  const _ElementoAviso({
    required this.aviso,
    required this.fecha,
    required this.alPulsar,
    super.key,
  });

  final Aviso aviso;
  final String fecha;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final comprobante = aviso.tipo == TipoAviso.comprobantePorRevisar;
    return ListTile(
      onTap: alPulsar,
      leading: CircleAvatar(
        backgroundColor: AppColors.secundario.withValues(alpha: 0.5),
        foregroundColor: AppColors.complementario,
        child: Icon(
          comprobante ? Icons.receipt_long_outlined : Icons.assignment_outlined,
        ),
      ),
      title: Text(
        aviso.titulo,
        style: textos.titleSmall?.copyWith(
          color: AppColors.texto,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        '${aviso.mensaje}\n$fecha',
        style: textos.bodySmall?.copyWith(color: AppColors.texto),
      ),
      isThreeLine: true,
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppColors.complementario,
      ),
    );
  }
}
