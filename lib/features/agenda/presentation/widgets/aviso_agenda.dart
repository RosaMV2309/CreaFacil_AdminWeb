import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/network/red.dart';
import '../../domain/agenda.dart';
import '../agenda_providers.dart';

/// Texto fijo del aviso previo (RF-18, RN-04).
const textoNoBloquea =
    'Puedes registrar el pedido igualmente, modificar las fechas o '
    'reprogramar.';

/// Línea legible de un cruce: servicio, cliente, fechas y días cruzados.
String lineaCruce(CruceAgenda c) {
  final e = c.evento;
  final dias = c.diasCruzados == 1 ? '1 día' : '${c.diasCruzados} días';
  final cruce = c.cruceDesde == c.cruceHasta
      ? Dia.formato(c.cruceDesde)
      : '${Dia.formato(c.cruceDesde)} – ${Dia.formato(c.cruceHasta)}';
  return '• ${e.nombreServicio} · ${e.clienteNombre} · '
      '${Dia.formato(e.fechaInicio)} – ${Dia.formato(e.fechaFin)} '
      '(se cruza: $cruce, $dias)';
}

/// Aviso de cruces de agenda (RF-17, RF-18). Advertencia si hay cruces con
/// trabajos confirmados; información si solo hay tentativos. Nunca bloquea.
class AvisoAgendaMensaje extends StatelessWidget {
  const AvisoAgendaMensaje({
    required this.aviso,
    this.pie,
    this.onClose,
    super.key,
  });

  final AvisoAgenda aviso;

  /// Texto final; si no se indica, el mensaje del servidor.
  final String? pie;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final lineas = [
      if (aviso.confirmados.isNotEmpty) ...[
        'Trabajos confirmados:',
        for (final c in aviso.confirmados) lineaCruce(c),
      ],
      if (aviso.tentativos.isNotEmpty) ...[
        'Tentativos (todavía no ocupan la agenda):',
        for (final c in aviso.tentativos) lineaCruce(c),
      ],
      ?(pie ?? aviso.mensaje),
    ];
    return CfMessage(
      title: aviso.hayConflicto
          ? 'Las fechas se cruzan con otros trabajos'
          : 'Hay tentativos en esas fechas',
      text: lineas.join('\n'),
      severity: aviso.hayConflicto
          ? CfMessageSeverity.warning
          : CfMessageSeverity.info,
      onClose: onClose,
    );
  }
}

/// Comprueba en el servidor si las fechas de los campos [inicio] y
/// [entrega] se cruzan con otros trabajos y muestra el aviso.
///
/// Solo llama a `/agenda/comprobar` cuando las dos fechas son válidas y
/// distintas de la última consulta (sin bucles) y de [omitir] (las fechas ya
/// guardadas). Las respuestas atrasadas se descartan. No bloquea nada.
class ComprobacionAgenda extends ConsumerStatefulWidget {
  const ComprobacionAgenda({
    required this.inicio,
    required this.entrega,
    this.pedidoIdExcluir,
    this.omitir,
    this.onAviso,
    super.key,
  });

  final TextEditingController inicio;
  final TextEditingController entrega;
  final String? pedidoIdExcluir;
  final (DateTime, DateTime)? omitir;

  /// Avisa al diálogo del último resultado (`null` si no hay).
  final ValueChanged<AvisoAgenda?>? onAviso;

  static const claveAviso = ValueKey('agenda-aviso-previo');
  static const claveSinCruces = ValueKey('agenda-sin-cruces');
  static const claveComprobando = ValueKey('agenda-comprobando');
  static const claveError = ValueKey('agenda-error-comprobar');

  @override
  ConsumerState<ComprobacionAgenda> createState() => _ComprobacionAgendaState();
}

class _ComprobacionAgendaState extends ConsumerState<ComprobacionAgenda> {
  (DateTime, DateTime)? _ultima;
  int _consulta = 0;
  bool _comprobando = false;
  AvisoAgenda? _aviso;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.inicio.addListener(_alCambiar);
    widget.entrega.addListener(_alCambiar);
  }

  @override
  void dispose() {
    widget.inicio.removeListener(_alCambiar);
    widget.entrega.removeListener(_alCambiar);
    super.dispose();
  }

  void _publicar(AvisoAgenda? aviso) {
    _aviso = aviso;
    widget.onAviso?.call(aviso);
  }

  void _alCambiar() {
    final inicio = Dia.leer(widget.inicio.text);
    final entrega = Dia.leer(widget.entrega.text);
    final par = inicio == null || entrega == null || entrega.isBefore(inicio)
        ? null
        : (inicio, entrega);
    if (par == _ultima) {
      return;
    }
    _ultima = par;
    final consulta = ++_consulta;
    if (par == null || par == widget.omitir) {
      setState(() {
        _comprobando = false;
        _error = null;
        _publicar(null);
      });
      return;
    }
    setState(() {
      _comprobando = true;
      _error = null;
      _publicar(null);
    });
    _comprobar(par, consulta);
  }

  Future<void> _comprobar((DateTime, DateTime) par, int consulta) async {
    AvisoAgenda? aviso;
    String? error;
    try {
      aviso = await ref
          .read(agendaRepositoryProvider)
          .comprobar(
            fechaInicio: par.$1,
            fechaEntregaPrevista: par.$2,
            pedidoIdExcluir: widget.pedidoIdExcluir,
          );
    } on ApiException catch (e) {
      // Un 400 lo explican los propios campos del formulario.
      error = e.estadoHttp == 400 ? null : e.mensaje;
    }
    if (!mounted || consulta != _consulta) {
      return;
    }
    setState(() {
      _comprobando = false;
      _error = error;
      _publicar(aviso);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final Widget? contenido;
    if (_comprobando) {
      contenido = const Align(
        key: ComprobacionAgenda.claveComprobando,
        alignment: Alignment.centerLeft,
        child: CfSpinner(size: 20, label: 'Comprobando la agenda…'),
      );
    } else if (_error != null) {
      contenido = CfMessage(
        key: ComprobacionAgenda.claveError,
        title: 'No se pudo comprobar la agenda',
        text: '$_error Puedes guardar igualmente.',
      );
    } else if (_aviso case final aviso? when aviso.tieneCruces) {
      contenido = AvisoAgendaMensaje(
        key: ComprobacionAgenda.claveAviso,
        aviso: aviso,
        pie: aviso.hayConflicto ? textoNoBloquea : null,
      );
    } else if (_aviso != null) {
      contenido = const CfMessage(
        key: ComprobacionAgenda.claveSinCruces,
        text: 'Sin cruces con otros trabajos en esas fechas.',
        severity: CfMessageSeverity.success,
      );
    } else {
      contenido = null;
    }
    if (contenido == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: tokens.espacioMd),
      child: contenido,
    );
  }
}
