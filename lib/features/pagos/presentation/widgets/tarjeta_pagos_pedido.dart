import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../agenda/domain/agenda.dart';
import '../../../agenda/presentation/widgets/aviso_agenda.dart';
import '../../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../../../cotizaciones/presentation/widgets/comunes_cotizaciones.dart';
import '../../../pedidos/presentation/widgets/comunes_pedidos.dart';
import '../../domain/pago.dart';
import '../pagos_providers.dart';
import 'comunes_pagos.dart';
import 'dialogo_registrar_pago.dart';

/// Tarjeta «Pagos» del detalle del pedido (v1.1; RN-02, RF-13): anticipo,
/// saldo y total pagado (montos del servidor), estados, si ocupa la agenda
/// (RN-06 propuesta), aviso de anticipo vencido (solo informativo), pagos
/// registrados y botones para registrar efectivo o transferencia.
class TarjetaPagosPedido extends ConsumerStatefulWidget {
  const TarjetaPagosPedido({required this.pedidoId, super.key});

  final String pedidoId;

  static const clave = ValueKey('pedido-pagos');
  static const claveAnticipo = ValueKey('pagos-anticipo');
  static const claveSaldo = ValueKey('pagos-saldo');
  static const claveTotal = ValueKey('pagos-total');
  static const claveOcupaAgenda = ValueKey('pagos-ocupa-agenda');
  static const claveVencido = ValueKey('pagos-anticipo-vencido');
  static const claveEfectivo = ValueKey('pagos-registrar-efectivo');
  static const claveTransferencia = ValueKey('pagos-registrar-transferencia');
  static const claveAviso = ValueKey('pagos-aviso');
  static const claveAvisoAgenda = ValueKey('pagos-aviso-agenda');
  static const claveLista = ValueKey('pagos-lista');

  static ValueKey<String> clavePago(String id) => ValueKey('pago-$id');

  static const textoVencido =
      'Pasó el plazo del anticipo sin confirmarlo. Es solo un aviso: el '
      'pedido no se cancela solo; decide tú cómo seguir.';

  @override
  ConsumerState<TarjetaPagosPedido> createState() => _TarjetaPagosPedidoState();
}

class _TarjetaPagosPedidoState extends ConsumerState<TarjetaPagosPedido> {
  AvisoCatalogo? _aviso;

  /// Cruces de agenda al registrar un anticipo (RN-04: solo aviso).
  AvisoAgenda? _avisoAgenda;

  Future<void> _registrar(PagoPedido pago, MetodoPago metodo) async {
    setState(() {
      _aviso = null;
      _avisoAgenda = null;
    });
    final r = await DialogoRegistrarPago.abrir(context, pago, metodo);
    if (r == null || !mounted) {
      return;
    }
    recargarPagos(ref, pedidoId: widget.pedidoId);
    _avisoAgenda = switch (r) {
      AccionRealizada(:final valor) => valor.avisoAgenda,
      AccionRechazada() => null,
    };
    setState(
      () => _aviso = switch (r) {
        AccionRealizada() => AvisoCatalogo(
          metodo == MetodoPago.efectivo
              ? 'Se registró el efectivo recibido.'
              : 'Se registró la transferencia.',
          titulo: 'Pago registrado',
        ),
        AccionRechazada(:final mensaje) => AvisoCatalogo(
          '$mensaje Se actualizaron los datos.',
          titulo: 'No se pudo registrar',
          severidad: CfMessageSeverity.error,
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(pagoPedidoProvider(widget.pedidoId));
    final pago = estado.value;
    final Widget cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = CfErrorState(
        title: 'No se pudieron cargar los pagos',
        message: error is ApiException ? error.mensaje : null,
        onRetry: () => ref.invalidate(pagoPedidoProvider(widget.pedidoId)),
      );
    } else if (pago == null) {
      cuerpo = const Center(child: CfSpinner(label: 'Cargando los pagos…'));
    } else {
      cuerpo = _contenido(context, pago, actualizando: estado.isLoading);
    }
    return CfCard(
      key: TarjetaPagosPedido.clave,
      title: 'Pagos',
      subtitle:
          'Registro de pagos hechos fuera de la app. Los montos los calcula '
          'el servidor.',
      child: cuerpo,
    );
  }

  Widget _contenido(
    BuildContext context,
    PagoPedido p, {
    required bool actualizando,
  }) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final r = p.resumen;
    Widget cifra(Key key, String titulo, String valor, Widget? etiqueta) =>
        ConstrainedBox(
          key: key,
          constraints: const BoxConstraints(minWidth: 150),
          child: CfCard(
            variant: CfCardVariant.pastel,
            padding: EdgeInsets.all(tokens.espacioMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(titulo, style: textos.bodySmall),
                Text(
                  valor,
                  style: textos.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (etiqueta != null) ...[
                  SizedBox(height: tokens.espacioXs),
                  etiqueta,
                ],
              ],
            ),
          ),
        );
    final registrables = p.tiposRegistrables;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_aviso != null) ...[
          _aviso!.mostrar(
            key: TarjetaPagosPedido.claveAviso,
            onClose: () => setState(() => _aviso = null),
          ),
          SizedBox(height: tokens.espacioMd),
        ],
        if (_avisoAgenda case final aviso? when aviso.tieneCruces) ...[
          AvisoAgendaMensaje(
            key: TarjetaPagosPedido.claveAvisoAgenda,
            aviso: aviso,
            onClose: () => setState(() => _avisoAgenda = null),
          ),
          SizedBox(height: tokens.espacioMd),
        ],
        Wrap(
          spacing: tokens.espacioMd,
          runSpacing: tokens.espacioMd,
          children: [
            cifra(
              TarjetaPagosPedido.claveAnticipo,
              'Anticipo (${r.porcentajeAnticipo} %)',
              r.anticipo.formateado,
              etiquetaEstadoAnticipo(r.estadoAnticipo),
            ),
            cifra(
              TarjetaPagosPedido.claveSaldo,
              'Saldo',
              r.saldo.formateado,
              etiquetaEstadoSaldo(r.estadoSaldo),
            ),
            cifra(
              TarjetaPagosPedido.claveTotal,
              'Total pagado',
              r.totalPagado.formateado,
              null,
            ),
          ],
        ),
        SizedBox(height: tokens.espacioMd),
        Align(
          alignment: Alignment.centerLeft,
          child: etiquetaOcupaAgenda(
            ocupa: p.ocupaAgenda,
            key: TarjetaPagosPedido.claveOcupaAgenda,
          ),
        ),
        if (p.anticipoVenceEn != null && !r.anticipoConfirmado) ...[
          SizedBox(height: tokens.espacioXs),
          Text(
            'El plazo del anticipo vence: '
            '${FormatoCotizacion.fecha(p.anticipoVenceEn!)}',
            style: textos.bodySmall,
          ),
        ],
        if (p.anticipoVencido) ...[
          SizedBox(height: tokens.espacioSm),
          const CfMessage(
            key: TarjetaPagosPedido.claveVencido,
            title: 'Anticipo vencido',
            text: TarjetaPagosPedido.textoVencido,
            severity: CfMessageSeverity.warning,
          ),
        ],
        SizedBox(height: tokens.espacioLg),
        Text(
          'Pagos registrados',
          style: textos.labelLarge?.copyWith(color: AppColors.complementario),
        ),
        SizedBox(height: tokens.espacioXs),
        if (p.pagos.isEmpty)
          const Text('Aún no hay pagos registrados.')
        else
          Column(
            key: TarjetaPagosPedido.claveLista,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final pago in p.pagos) _FilaPago(pago: pago)],
          ),
        if (registrables.isNotEmpty) ...[
          SizedBox(height: tokens.espacioMd),
          Wrap(
            spacing: tokens.espacioSm,
            runSpacing: tokens.espacioSm,
            children: [
              CfButton(
                key: TarjetaPagosPedido.claveEfectivo,
                label: 'Registrar efectivo',
                icon: Icons.payments_outlined,
                variant: CfButtonVariant.outlined,
                onPressed: actualizando
                    ? null
                    : () => _registrar(p, MetodoPago.efectivo),
              ),
              CfButton(
                key: TarjetaPagosPedido.claveTransferencia,
                label: 'Registrar transferencia',
                icon: Icons.account_balance_outlined,
                variant: CfButtonVariant.outlined,
                onPressed: actualizando
                    ? null
                    : () => _registrar(p, MetodoPago.transferencia),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _FilaPago extends StatelessWidget {
  const _FilaPago({required this.pago});

  final Pago pago;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final p = pago;
    return Container(
      key: TarjetaPagosPedido.clavePago(p.id),
      padding: EdgeInsets.symmetric(vertical: tokens.espacioSm),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borde)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: tokens.espacioSm,
            runSpacing: tokens.espacioXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${descripcionPago(p)} · ${p.monto.formateado}',
                style: textos.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              etiquetaEstadoPago(p.estado),
            ],
          ),
          Text(
            'Pagado el ${Dia.formato(p.fechaPago)}'
            '${p.referencia == null ? '' : ' · Ref. ${p.referencia}'}'
            ' · Registró ${p.registradoPor.nombre}'
            '${p.revisadoPor == null ? '' : ' · Revisó ${p.revisadoPor!.nombre}'}',
            style: textos.bodySmall,
          ),
          if (p.motivoRechazo != null)
            Text('Motivo: «${p.motivoRechazo}»', style: textos.bodySmall),
          if (p.comentario != null)
            Text('Nota interna: ${p.comentario}', style: textos.bodySmall),
        ],
      ),
    );
  }
}
