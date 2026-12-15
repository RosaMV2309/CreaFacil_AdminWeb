import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../../core/router/rutas.dart';
import '../../../agenda/domain/agenda.dart';
import '../../../agenda/presentation/widgets/aviso_agenda.dart';
import '../../../cotizaciones/domain/cotizacion.dart';
import '../../domain/pedido.dart';
import '../pedidos_providers.dart';
import 'comunes_pedidos.dart';

/// Diálogo «Convertir en pedido» [RF-12][RF-16][RN-02].
///
/// Solo pide fechas, duración opcional, notas internas y un comentario
/// visible para el cliente. El precio acordado lo copia el servidor
/// (precio final o, si no hay, el estimado aceptado) y no se envía.
class DialogoConvertirPedido extends ConsumerStatefulWidget {
  const DialogoConvertirPedido({required this.cotizacion, super.key});

  final CotizacionResumen cotizacion;

  static const claveInicio = ValueKey('convertir-inicio');
  static const claveEntrega = ValueKey('convertir-entrega');
  static const claveDuracion = ValueKey('convertir-duracion');
  static const claveNotas = ValueKey('convertir-notas');
  static const claveComentario = ValueKey('convertir-comentario');
  static const claveConfirmar = ValueKey('convertir-confirmar');
  static const claveCancelar = ValueKey('convertir-cancelar');
  static const claveError = ValueKey('convertir-error');
  static const clavePrecio = ValueKey('convertir-precio');

  static const textoPrecioFijo = 'Este precio queda fijo en el pedido.';
  static const textoComentario = 'El cliente verá este comentario.';
  static const textoDuracion =
      'Opcional. Si la dejas vacía, el servidor usará los días entre el '
      'inicio y la entrega, ambos incluidos.';

  static Future<ResultadoAccion<PedidoDetalle>?> abrir(
    BuildContext context,
    CotizacionResumen cotizacion,
  ) => CfDialog.mostrar<ResultadoAccion<PedidoDetalle>>(
    context,
    builder: (_) => DialogoConvertirPedido(cotizacion: cotizacion),
  );

  /// Abre el diálogo; si se crea el pedido, recarga las listas y navega a
  /// él. Devuelve el mensaje del 409/404 (hay que recargar) o `null`.
  static Future<String?> convertirYNavegar(
    BuildContext context,
    WidgetRef ref,
    CotizacionResumen cotizacion,
  ) async {
    final r = await abrir(context, cotizacion);
    if (r == null || !context.mounted) {
      return null;
    }
    switch (r) {
      case AccionRealizada(:final valor):
        recargarTrasConvertir(ref);
        // El detalle muestra el avisoAgenda de la respuesta (RN-04).
        GoRouter.of(context)
            .go(Rutas.pedido(valor.id), extra: valor.avisoAgenda);
        return null;
      case AccionRechazada(:final mensaje):
        return mensaje;
    }
  }

  @override
  ConsumerState<DialogoConvertirPedido> createState() =>
      _DialogoConvertirPedidoState();
}

class _DialogoConvertirPedidoState
    extends ConsumerState<DialogoConvertirPedido> {
  static const _campos = {
    'fechaInicio',
    'fechaEntregaPrevista',
    'duracionEstimadaDias',
    'notas',
    'comentario',
  };

  final _formulario = GlobalKey<FormState>();
  final _inicio = TextEditingController();
  final _entrega = TextEditingController();
  final _duracion = TextEditingController();
  final _notas = TextEditingController();
  final _comentario = TextEditingController();
  late final DateTime _hoy = Dia.de(ref.read(relojProvider)());
  bool _enviando = false;
  Map<String, String> _errores = const {};
  String? _error;

  /// Último aviso de `/agenda/comprobar` (RF-17); no bloquea (RN-04).
  AvisoAgenda? _avisoAgenda;

  @override
  void dispose() {
    for (final c in [_inicio, _entrega, _duracion, _notas, _comentario]) {
      c.dispose();
    }
    super.dispose();
  }

  void _limpiar(String campo) {
    if (_errores.containsKey(campo)) {
      setState(() => _errores = {..._errores}..remove(campo));
    }
  }

  Future<void> _confirmar() async {
    if (_enviando) {
      return;
    }
    setState(() {
      _errores = const {};
      _error = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !(_formulario.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _enviando = true);
    final duracion = _duracion.text.trim();
    final datos = DatosNuevoPedido(
      cotizacionId: widget.cotizacion.id,
      fechaInicio: Dia.leer(_inicio.text)!,
      fechaEntregaPrevista: Dia.leer(_entrega.text)!,
      duracionEstimadaDias: duracion.isEmpty ? null : int.parse(duracion),
      notas: _notas.text,
      comentario: _comentario.text,
    );
    try {
      final pedido = await ref.read(pedidosRepositoryProvider).crear(datos);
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
        _errores = r.porCampo;
        _error = r.aviso;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final c = widget.cotizacion;
    final espacio = SizedBox(height: tokens.espacioMd);
    return CfDialog(
      titulo: 'Convertir en pedido',
      subtitulo: '${c.servicioNombre} · ${c.cliente.nombre}',
      cerrable: !_enviando,
      anchoMaximo: 620,
      acciones: [
        CfButton(
          key: DialogoConvertirPedido.claveCancelar,
          label: 'Cancelar',
          variant: CfButtonVariant.text,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        CfButton(
          key: DialogoConvertirPedido.claveConfirmar,
          label: _avisoAgenda?.hayConflicto ?? false
              ? 'Registrar igualmente'
              : 'Crear pedido',
          icon: Icons.assignment_turned_in_outlined,
          loading: _enviando,
          onPressed: _confirmar,
        ),
      ],
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            CfCard(
              key: DialogoConvertirPedido.clavePrecio,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Precio acordado', style: textos.labelLarge),
                  Text(
                    c.precioAcordado.formateado,
                    style: textos.headlineSmall,
                  ),
                  Text(
                    c.precioFinal != null
                        ? 'Precio final confirmado.'
                        : 'Valor estimado que aceptó el cliente.',
                    style: textos.bodySmall,
                  ),
                  SizedBox(height: tokens.espacioSm),
                  const CfMessage(
                    text: DialogoConvertirPedido.textoPrecioFijo,
                    severity: CfMessageSeverity.warning,
                  ),
                ],
              ),
            ),
            SizedBox(height: tokens.espacioLg),
            if (_error != null) ...[
              CfMessage(
                key: DialogoConvertirPedido.claveError,
                title: 'No se pudo crear el pedido',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              SizedBox(height: tokens.espacioLg),
            ],
            CampoFecha(
              key: DialogoConvertirPedido.claveInicio,
              label: 'Fecha de inicio',
              helper: 'Desde hoy (${Dia.formato(_hoy)}).',
              controller: _inicio,
              primera: _hoy,
              enabled: !_enviando,
              errorText: _errores['fechaInicio'],
              onChanged: (_) => _limpiar('fechaInicio'),
              validator: (t) =>
                  (t ?? '').trim().isNotEmpty && Dia.leer(t!) == null
                  ? 'La fecha debe tener el formato dd/mm/aaaa.'
                  : ValidacionesPedido.fechaInicio(
                      Dia.leer(t ?? ''),
                      hoy: _hoy,
                    ),
            ),
            espacio,
            CampoFecha(
              key: DialogoConvertirPedido.claveEntrega,
              label: 'Fecha de entrega prevista',
              helper: 'Igual o posterior a la fecha de inicio.',
              controller: _entrega,
              primera: Dia.leer(_inicio.text) ?? _hoy,
              enabled: !_enviando,
              errorText: _errores['fechaEntregaPrevista'],
              onChanged: (_) => _limpiar('fechaEntregaPrevista'),
              validator: (t) =>
                  (t ?? '').trim().isNotEmpty && Dia.leer(t!) == null
                  ? 'La fecha debe tener el formato dd/mm/aaaa.'
                  : ValidacionesPedido.fechaEntrega(
                      Dia.leer(t ?? ''),
                      inicio: Dia.leer(_inicio.text),
                      hoy: _hoy,
                    ),
            ),
            ComprobacionAgenda(
              inicio: _inicio,
              entrega: _entrega,
              onAviso: (a) => setState(() => _avisoAgenda = a),
            ),
            espacio,
            CfInputText(
              key: DialogoConvertirPedido.claveDuracion,
              label: 'Duración estimada en días (opcional)',
              helper: DialogoConvertirPedido.textoDuracion,
              controller: _duracion,
              enabled: !_enviando,
              keyboardType: TextInputType.number,
              maxLength: 3,
              prefixIcon: Icons.timelapse_rounded,
              validator: ValidacionesPedido.duracion,
              errorText: _errores['duracionEstimadaDias'],
              onChanged: (_) => _limpiar('duracionEstimadaDias'),
            ),
            espacio,
            CfTextarea(
              key: DialogoConvertirPedido.claveNotas,
              label: 'Notas internas (opcional)',
              helper: 'Solo las ves tú; el cliente no las ve.',
              controller: _notas,
              enabled: !_enviando,
              maxLength: ValidacionesPedido.maximoNotas,
              validator: ValidacionesPedido.notas,
              errorText: _errores['notas'],
              onChanged: (_) => _limpiar('notas'),
            ),
            espacio,
            CfTextarea(
              key: DialogoConvertirPedido.claveComentario,
              label: 'Comentario para el cliente (opcional)',
              helper: DialogoConvertirPedido.textoComentario,
              controller: _comentario,
              enabled: !_enviando,
              minLines: 2,
              maxLength: ValidacionesPedido.maximoComentario,
              validator: ValidacionesPedido.comentario,
              errorText: _errores['comentario'],
              onChanged: (_) => _limpiar('comentario'),
            ),
          ],
        ),
      ),
    );
  }
}
