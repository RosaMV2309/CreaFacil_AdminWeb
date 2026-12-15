import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../../agenda/domain/agenda.dart';
import '../../../agenda/presentation/widgets/aviso_agenda.dart';
import '../../domain/pedido.dart';
import '../pedidos_providers.dart';
import 'comunes_pedidos.dart';

/// Editar fechas, duración y notas de un pedido que no está en un estado
/// final [RF-16]. El precio acordado nunca se edita (RN-02). Solo se envían
/// los campos que cambian.
class DialogoEditarPedido extends ConsumerStatefulWidget {
  const DialogoEditarPedido({required this.pedido, super.key});

  final PedidoDetalle pedido;

  static const claveInicio = ValueKey('editar-inicio');
  static const claveEntrega = ValueKey('editar-entrega');
  static const claveDuracion = ValueKey('editar-duracion');
  static const claveNotas = ValueKey('editar-notas');
  static const claveGuardar = ValueKey('editar-guardar');
  static const claveCancelar = ValueKey('editar-cancelar');
  static const claveError = ValueKey('editar-error');

  static Future<ResultadoAccion<PedidoDetalle>?> abrir(
    BuildContext context,
    PedidoDetalle pedido,
  ) => CfDialog.mostrar<ResultadoAccion<PedidoDetalle>>(
    context,
    builder: (_) => DialogoEditarPedido(pedido: pedido),
  );

  @override
  ConsumerState<DialogoEditarPedido> createState() =>
      _DialogoEditarPedidoState();
}

class _DialogoEditarPedidoState extends ConsumerState<DialogoEditarPedido> {
  static const _campos = {
    'fechaInicio',
    'fechaEntregaPrevista',
    'duracionEstimadaDias',
    'notas',
  };

  final _formulario = GlobalKey<FormState>();
  late final _inicio = TextEditingController(
    text: Dia.formato(widget.pedido.fechaInicio),
  );
  late final _entrega = TextEditingController(
    text: Dia.formato(widget.pedido.fechaEntregaPrevista),
  );
  late final _duracion = TextEditingController(
    text: '${widget.pedido.duracionEstimadaDias}',
  );
  late final _notas = TextEditingController(text: widget.pedido.notas ?? '');
  late final DateTime _hoy = Dia.de(ref.read(relojProvider)());
  bool _enviando = false;
  Map<String, String> _errores = const {};
  String? _error;

  /// Último aviso de `/agenda/comprobar` (RF-17); no bloquea (RN-04).
  AvisoAgenda? _avisoAgenda;

  @override
  void dispose() {
    for (final c in [_inicio, _entrega, _duracion, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  void _limpiar(String campo) {
    if (_errores.containsKey(campo) || _error != null) {
      setState(() {
        _errores = {..._errores}..remove(campo);
        _error = null;
      });
    }
  }

  DatosEdicionPedido _cambios() {
    final p = widget.pedido;
    final inicio = Dia.leer(_inicio.text)!;
    final entrega = Dia.leer(_entrega.text)!;
    final duracion = int.parse(_duracion.text.trim());
    final notas = _notas.text.trim();
    return DatosEdicionPedido(
      fechaInicio: inicio == p.fechaInicio ? null : inicio,
      fechaEntregaPrevista: entrega == p.fechaEntregaPrevista ? null : entrega,
      duracionEstimadaDias: duracion == p.duracionEstimadaDias
          ? null
          : duracion,
      cambiaNotas: notas != (p.notas ?? ''),
      notas: notas,
    );
  }

  Future<void> _guardar() async {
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
    final datos = _cambios();
    if (datos.vacio) {
      setState(() => _error = 'No has cambiado ningún dato.');
      return;
    }
    setState(() => _enviando = true);
    try {
      final pedido = await ref
          .read(pedidosRepositoryProvider)
          .editar(widget.pedido.id, datos);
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

  String? _validarFecha(String? t, String? Function(DateTime?) regla) =>
      (t ?? '').trim().isNotEmpty && Dia.leer(t!) == null
      ? 'La fecha debe tener el formato dd/mm/aaaa.'
      : regla(Dia.leer(t ?? ''));

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final p = widget.pedido;
    final espacio = SizedBox(height: tokens.espacioMd);
    return CfDialog(
      titulo: 'Editar fechas y notas',
      subtitulo: '${p.nombreServicio} · ${p.cliente.nombre}',
      cerrable: !_enviando,
      anchoMaximo: 620,
      acciones: [
        CfButton(
          key: DialogoEditarPedido.claveCancelar,
          label: 'Cancelar',
          variant: CfButtonVariant.text,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        CfButton(
          key: DialogoEditarPedido.claveGuardar,
          label: _avisoAgenda?.hayConflicto ?? false
              ? 'Guardar igualmente'
              : 'Guardar cambios',
          icon: Icons.save_outlined,
          loading: _enviando,
          onPressed: _guardar,
        ),
      ],
      child: Form(
        key: _formulario,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            CfMessage(
              text:
                  'El precio acordado (${p.precioAcordado.formateado}) no se '
                  'puede cambiar.',
            ),
            SizedBox(height: tokens.espacioLg),
            if (_error != null) ...[
              CfMessage(
                key: DialogoEditarPedido.claveError,
                title: 'No se pudo guardar',
                text: _error!,
                severity: CfMessageSeverity.error,
              ),
              SizedBox(height: tokens.espacioLg),
            ],
            CampoFecha(
              key: DialogoEditarPedido.claveInicio,
              label: 'Fecha de inicio',
              helper: 'Si la cambias, desde hoy (${Dia.formato(_hoy)}).',
              controller: _inicio,
              primera: p.fechaInicio.isBefore(_hoy) ? p.fechaInicio : _hoy,
              enabled: !_enviando,
              errorText: _errores['fechaInicio'],
              onChanged: (_) => _limpiar('fechaInicio'),
              validator: (t) => _validarFecha(
                t,
                (f) => ValidacionesPedido.fechaInicio(
                  f,
                  hoy: _hoy,
                  // La fecha guardada puede quedar en el pasado.
                  exigirDesdeHoy: f != p.fechaInicio,
                ),
              ),
            ),
            espacio,
            CampoFecha(
              key: DialogoEditarPedido.claveEntrega,
              label: 'Fecha de entrega prevista',
              controller: _entrega,
              primera: Dia.leer(_inicio.text) ?? p.fechaInicio,
              enabled: !_enviando,
              errorText: _errores['fechaEntregaPrevista'],
              onChanged: (_) => _limpiar('fechaEntregaPrevista'),
              validator: (t) => _validarFecha(
                t,
                (f) => ValidacionesPedido.fechaEntrega(
                  f,
                  inicio: Dia.leer(_inicio.text),
                  hoy: _hoy,
                ),
              ),
            ),
            ComprobacionAgenda(
              inicio: _inicio,
              entrega: _entrega,
              pedidoIdExcluir: p.id,
              // Con las fechas guardadas no se vuelve a comprobar.
              omitir: (p.fechaInicio, p.fechaEntregaPrevista),
              onAviso: (a) => setState(() => _avisoAgenda = a),
            ),
            espacio,
            CfInputText(
              key: DialogoEditarPedido.claveDuracion,
              label: 'Duración estimada en días',
              helper:
                  'No puede superar los días entre el inicio y la entrega '
                  '(lo comprueba el servidor).',
              controller: _duracion,
              enabled: !_enviando,
              keyboardType: TextInputType.number,
              maxLength: 3,
              prefixIcon: Icons.timelapse_rounded,
              validator: (t) => (t ?? '').trim().isEmpty
                  ? 'Escribe la duración en días.'
                  : ValidacionesPedido.duracion(t),
              errorText: _errores['duracionEstimadaDias'],
              onChanged: (_) => _limpiar('duracionEstimadaDias'),
            ),
            espacio,
            CfTextarea(
              key: DialogoEditarPedido.claveNotas,
              label: 'Notas internas',
              helper: 'Solo las ves tú. Déjalas vacías para borrarlas.',
              controller: _notas,
              enabled: !_enviando,
              maxLength: ValidacionesPedido.maximoNotas,
              validator: ValidacionesPedido.notas,
              errorText: _errores['notas'],
              onChanged: (_) => _limpiar('notas'),
            ),
          ],
        ),
      ),
    );
  }
}
