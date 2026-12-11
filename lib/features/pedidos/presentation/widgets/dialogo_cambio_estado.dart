import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/network/red.dart';
import '../../../../core/theme/app_colors.dart';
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
  String? _errorComentario;
  String? _error;

  bool get _cancela => widget.destino == EstadoPedido.cancelado;

  @override
  void dispose() {
    _comentario.dispose();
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
    });
    try {
      final pedido = await ref
          .read(pedidosRepositoryProvider)
          .cambiarEstado(
            widget.pedido.id,
            DatosCambioEstado(
              estado: widget.destino,
              comentario: _comentario.text,
            ),
          );
      if (mounted) {
        Navigator.of(context).pop(AccionRealizada(pedido));
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      final r = repartirError<PedidoDetalle>(error, const {'comentario'});
      if (r.rechazo != null) {
        Navigator.of(context).pop(r.rechazo);
        return;
      }
      setState(() {
        _enviando = false;
        _errorComentario = r.porCampo['comentario'];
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
}
