import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../catalogo/domain/precio.dart';
import '../../../pagos/domain/pago.dart';
import '../../domain/pedido.dart';
import '../pedidos_providers.dart';
import 'comunes_pedidos.dart';

/// Confirmación de un cambio de estado con comentario opcional [RF-13].
///
/// Cancelar pide una confirmación reforzada: aviso de que es definitivo y
/// una casilla que hay que marcar antes de confirmar.
class DialogoCambioEstado extends ConsumerStatefulWidget {
  const DialogoCambioEstado({
    required this.pedido,
    required this.destino,
    super.key,
  });

  final PedidoResumen pedido;
  final EstadoPedido destino;

  static const claveComentario = ValueKey('estado-comentario');
  static const claveConfirmar = ValueKey('estado-confirmar');
  static const claveCancelar = ValueKey('estado-cancelar');
  static const claveCasilla = ValueKey('estado-casilla-cancelar');
  static const claveError = ValueKey('estado-error');
  static const clavePagoFinal = ValueKey('estado-pago-final');
  static const claveMetodo = ValueKey('estado-pago-metodo');
  static const claveFechaPago = ValueKey('estado-pago-fecha');
  static const claveReferencia = ValueKey('estado-pago-referencia');

  static const textoPagoFinal =
      'Si el cliente paga lo que falta al recoger, regístralo aquí. El monto '
      'lo fija el servidor. Si no lo registras, el saldo queda pendiente (no '
      'bloquea la entrega).';

  /// «Registrar el último abono ahora por $ X» (X = saldo pendiente del
  /// servidor).
  static String tituloPagoFinal(Precio? saldo) => saldo == null
      ? 'Registrar el último abono ahora'
      : 'Registrar el último abono ahora por ${saldo.formateado}';

  static const textoComentario = 'El cliente verá este comentario.';
  static const textoCancelacion =
      'Cancelar es definitivo: el pedido ya no podrá cambiar de estado ni '
      'editarse.';

  static Future<ResultadoAccion<PedidoDetalle>?> abrir(
    BuildContext context,
    PedidoResumen pedido,
    EstadoPedido destino,
  ) => CfDialog.mostrar<ResultadoAccion<PedidoDetalle>>(
    context,
    builder: (_) => DialogoCambioEstado(pedido: pedido, destino: destino),
  );

  @override
  ConsumerState<DialogoCambioEstado> createState() =>
      _DialogoCambioEstadoState();
}

class _DialogoCambioEstadoState extends ConsumerState<DialogoCambioEstado> {
  final _formulario = GlobalKey<FormState>();
  final _comentario = TextEditingController();
  bool _enviando = false;
  bool _entendido = false;
  bool _pagoFinal = false;
  MetodoPago _metodo = MetodoPago.efectivo;
  final _fechaPago = TextEditingController();
  final _referencia = TextEditingController();
  Map<String, String> _errores = const {};
  String? _errorComentario;
  String? _error;

  bool get _cancela => widget.destino == EstadoPedido.cancelado;

  /// Último abono al entregar: solo si queda saldo pendiente según el
  /// servidor (o si la vista aún no trae los pagos).
  bool get _ofrecePagoFinal {
    final pagos = widget.pedido.pagos;
    return widget.destino == EstadoPedido.entregado &&
        (pagos == null || pagos.saldoPendiente.centavos > 0);
  }

  static const _campos = {
    'comentario',
    'pagoSaldo.metodo',
    'pagoSaldo.fechaPago',
    'pagoSaldo.referencia',
  };

  @override
  void initState() {
    super.initState();
    _fechaPago.text = Dia.formato(ref.read(relojProvider)());
  }

  @override
  void dispose() {
    _comentario.dispose();
    _fechaPago.dispose();
    _referencia.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_enviando || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
      _errorComentario = null;
      _errores = const {};
    });
    try {
      final pedido = await ref
          .read(pedidosRepositoryProvider)
          .cambiarEstado(
            widget.pedido.id,
            DatosCambioEstado(
              estado: widget.destino,
              comentario: _comentario.text,
              pagoSaldo: _ofrecePagoFinal && _pagoFinal
                  ? DatosPagoSaldo(
                      metodo: _metodo,
                      fechaPago: Dia.leer(_fechaPago.text)!,
                      referencia: _referencia.text,
                    )
                  : null,
            ),
          );
      if (mounted) {
        Navigator.of(context).pop(AccionRealizada(pedido));
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final r = repartirError<PedidoDetalle>(error, _campos);
      if (r.rechazo != null) {
        Navigator.of(context).pop(r.rechazo);
        return;
      }
      setState(() {
        _enviando = false;
        _errorComentario = r.porCampo['comentario'];
        _errores = r.porCampo;
        _error = r.aviso;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final p = widget.pedido;
    return CfDialog(
      titulo: widget.destino.accion,
      subtitulo:
          '${p.nombreServicio} · ${p.cliente.nombre}: '
          '${p.estado.etiqueta} → ${widget.destino.etiqueta}',
      cerrable: !_enviando,
      acciones: [
        CfButton(
          key: DialogoCambioEstado.claveCancelar,
          label: 'Volver',
          variant: CfButtonVariant.text,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        CfButton(
          key: DialogoCambioEstado.claveConfirmar,
          label: _cancela ? 'Sí, cancelar el pedido' : 'Confirmar',
          variant: _cancela ? CfButtonVariant.danger : CfButtonVariant.primary,
          icon: _cancela ? Icons.cancel_outlined : Icons.check_rounded,
          loading: _enviando,
          onPressed: _cancela && !_entendido ? null : _confirmar,
        ),
      ],
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_cancela) ...[
              const CfMessage(
                title: 'Acción definitiva',
                text: DialogoCambioEstado.textoCancelacion,
                severity: CfMessageSeverity.error,
              ),
              SizedBox(height: tokens.espacioSm),
              CheckboxListTile(
                key: DialogoCambioEstado.claveCasilla,
                value: _entendido,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: AppColors.primario,
                title: const Text(
                  'Entiendo que el pedido cancelado no se puede reactivar.',
                ),
                onChanged: _enviando
                    ? null
                    : (v) => setState(() => _entendido = v ?? false),
              ),
              SizedBox(height: tokens.espacioMd),
            ] else ...[
              Text(
                '¿Pasar el pedido a «${widget.destino.etiqueta}»?',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              SizedBox(height: tokens.espacioLg),
            ],
            if (_error != null) ...[
              CfMessage(
                key: DialogoCambioEstado.claveError,
                title: 'No se pudo cambiar el estado',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              SizedBox(height: tokens.espacioLg),
            ],
            if (_ofrecePagoFinal) ...[
              _seccionPagoFinal(context),
              SizedBox(height: tokens.espacioLg),
            ],
            CfTextarea(
              key: DialogoCambioEstado.claveComentario,
              label: 'Comentario para el cliente (opcional)',
              helper: DialogoCambioEstado.textoComentario,
              controller: _comentario,
              enabled: !_enviando,
              minLines: 2,
              maxLength: ValidacionesPedido.maximoComentario,
              validator: ValidacionesPedido.comentario,
              errorText: _errorComentario,
            ),
          ],
        ),
      ),
    );
  }

  /// «Registrar el pago final ahora» (opcional) → `pagoSaldo`.
  Widget _seccionPagoFinal(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final hoy = ref.read(relojProvider)();
    final resumen = widget.pedido.pagos;
    final saldo = resumen?.saldoPendiente;
    final enRevision = resumen?.totalEnRevision;
    return CfCard(
      key: DialogoCambioEstado.clavePagoFinal,
      variant: CfCardVariant.pastel,
      padding: EdgeInsets.all(tokens.espacioMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          CheckboxListTile(
            value: _pagoFinal,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.primario,
            title: Text(DialogoCambioEstado.tituloPagoFinal(saldo)),
            subtitle: Text(
              [
                if (saldo != null) 'Saldo pendiente: ${saldo.formateado}.',
                if (enRevision != null && enRevision.centavos > 0)
                  'Hay ${enRevision.formateado} en abonos por revisar (no se '
                      'incluyen).',
                DialogoCambioEstado.textoPagoFinal,
              ].join(' '),
              style: textos.bodySmall,
            ),
            onChanged: _enviando
                ? null
                : (v) => setState(() => _pagoFinal = v ?? false),
          ),
          if (_pagoFinal) ...[
            SizedBox(height: tokens.espacioSm),
            CfSelect<MetodoPago>(
              key: DialogoCambioEstado.claveMetodo,
              label: 'Método del pago final',
              valor: _metodo,
              errorText: _errores['pagoSaldo.metodo'],
              opciones: [
                for (final m in MetodoPago.values) CfOpcion(m, m.etiqueta),
              ],
              onChanged: _enviando ? null : (m) => setState(() => _metodo = m),
            ),
            SizedBox(height: tokens.espacioMd),
            CampoFecha(
              key: DialogoCambioEstado.claveFechaPago,
              label: 'Fecha del pago final',
              controller: _fechaPago,
              enabled: !_enviando,
              primera: DateTime(hoy.year, hoy.month, hoy.day - 365),
              errorText: _errores['pagoSaldo.fechaPago'],
              validator: (t) {
                final d = Dia.leer(t ?? '');
                if ((t ?? '').trim().isNotEmpty && d == null) {
                  return 'Usa el formato dd/mm/aaaa.';
                }
                return ValidacionesPagos.fechaPago(d, hoy: hoy);
              },
            ),
            if (_metodo == MetodoPago.transferencia) ...[
              SizedBox(height: tokens.espacioMd),
              CfInputText(
                key: DialogoCambioEstado.claveReferencia,
                label: 'Referencia de la transferencia',
                controller: _referencia,
                enabled: !_enviando,
                maxLength: 40,
                prefixIcon: Icons.tag_rounded,
                validator: ValidacionesPagos.referencia,
                errorText: _errores['pagoSaldo.referencia'],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
