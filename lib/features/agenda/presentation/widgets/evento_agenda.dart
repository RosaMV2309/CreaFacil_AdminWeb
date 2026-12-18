import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/cf_components.dart';
import '../../../../core/fechas/dia.dart';
import '../../../../core/router/rutas.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../cotizaciones/presentation/widgets/desglose_cotizacion.dart';
import '../../domain/agenda.dart';

/// Nombres de los meses y de los días en español (sin depender del locale).
abstract final class TextosCalendario {
  static const meses = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  static const diasCortos = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  static const dias = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];

  /// «Diciembre de 2026».
  static String mes(DateTime mes) {
    final nombre = meses[mes.month - 1];
    return '${nombre[0].toUpperCase()}${nombre.substring(1)} de ${mes.year}';
  }

  /// «Lunes 14 de diciembre».
  static String dia(DateTime dia) {
    final nombre = dias[dia.weekday - 1];
    return '${nombre[0].toUpperCase()}${nombre.substring(1)} ${dia.day} de '
        '${meses[dia.month - 1]}';
  }
}

/// Clave estable de un evento (pedido o solicitud).
String idEvento(EventoAgenda e) =>
    '${e.tipo.api}-${e.pedidoId ?? e.solicitudId ?? e.clienteId}';

/// Dibuja un borde discontinuo redondeado (tentativos, RF-19).
class BordeDiscontinuo extends CustomPainter {
  const BordeDiscontinuo({required this.color, required this.radio});

  final Color color;
  final double radio;

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final camino = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radio)),
      );
    for (final PathMetric m in camino.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), pincel);
      }
    }
  }

  @override
  bool shouldRepaint(BordeDiscontinuo oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radio != radio;
}

/// Píldora de un evento con el estilo de su tipo (RF-19):
/// confirmado sólido azul, tentativo pastel con borde discontinuo y
/// etiqueta «Tentativo», entregado atenuado.
class ChipEvento extends StatelessWidget {
  const ChipEvento({
    required this.evento,
    required this.onTap,
    this.compacto = true,
    super.key,
  });

  final EventoAgenda evento;
  final VoidCallback onTap;

  /// En la celda del calendario: una sola línea.
  final bool compacto;

  /// En la lista móvil se añade el [dia] para que la clave sea única.
  static ValueKey<String> clave(EventoAgenda e, [DateTime? dia]) => ValueKey(
    'evento-${idEvento(e)}${dia == null ? '' : '-${Dia.aApi(dia)}'}',
  );

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final e = evento;
    final radio = tokens.radioSm;
    final (Color fondo, Color texto, IconData icono) = switch (e.tipo) {
      TipoEventoAgenda.confirmado => (
        AppColors.complementario,
        AppColors.blanco,
        Icons.event_available_rounded,
      ),
      TipoEventoAgenda.tentativo => (
        AppColors.secundario.withValues(alpha: 0.45),
        AppColors.texto,
        e.esAceptadaSinPedido
            ? Icons.assignment_turned_in_outlined
            : Icons.hourglass_empty_rounded,
      ),
      TipoEventoAgenda.entregado => (
        AppColors.fondo,
        AppColors.texto,
        Icons.check_rounded,
      ),
    };
    final estilo = (compacto ? textos.labelSmall : textos.labelMedium)
        ?.copyWith(color: texto, fontWeight: FontWeight.w700);
    final titulo = e.tipo != TipoEventoAgenda.tentativo
        ? e.nombreServicio
        : e.esAceptadaSinPedido
        ? 'Aceptada · ${e.nombreServicio}'
        : 'Tentativo · ${e.nombreServicio}';
    final detalle = compacto
        ? null
        : [
            e.clienteNombre,
            '${Dia.formato(e.fechaInicio)} – ${Dia.formato(e.fechaFin)}',
            ?e.motivoTentativo,
          ].join(' · ');

    Widget contenido = Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.espacioSm,
        vertical: compacto ? 2 : tokens.espacioSm,
      ),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(radio),
        border: e.tipo == TipoEventoAgenda.entregado
            ? Border.all(color: AppColors.borde)
            : null,
      ),
      child: Row(
        children: [
          Icon(icono, size: compacto ? 12 : 16, color: texto),
          SizedBox(width: tokens.espacioXs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  titulo,
                  style: estilo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (detalle != null)
                  Text(
                    detalle,
                    style: textos.bodySmall?.copyWith(color: texto),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (e.tipo == TipoEventoAgenda.tentativo) {
      contenido = CustomPaint(
        foregroundPainter: BordeDiscontinuo(
          color: e.esAceptadaSinPedido
              ? AppColors.complementario
              : AppColors.primario,
          radio: radio,
        ),
        child: contenido,
      );
    } else if (e.tipo == TipoEventoAgenda.entregado) {
      contenido = Opacity(opacity: 0.7, child: contenido);
    }
    return Semantics(
      button: true,
      label:
          '${e.tipo.etiqueta}: ${e.nombreServicio}, ${e.clienteNombre}'
          '${e.motivoTentativo == null ? '' : ', ${e.motivoTentativo}'}',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(radio),
          onTap: onTap,
          child: contenido,
        ),
      ),
    );
  }
}

/// Leyenda de los tipos de evento (RF-19).
class LeyendaAgenda extends StatelessWidget {
  const LeyendaAgenda({required this.mostrarEntregados, super.key});

  final bool mostrarEntregados;

  static const clave = ValueKey('agenda-leyenda');
  static const claveAceptada = ValueKey('agenda-leyenda-aceptada');

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    Widget muestra(TipoEventoAgenda tipo, String texto) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Muestra(tipo: tipo, radio: tokens.radioSm),
        SizedBox(width: tokens.espacioXs),
        Flexible(child: Text(texto, style: textos.bodySmall)),
      ],
    );
    return Semantics(
      container: true,
      label: 'Leyenda de la agenda',
      child: Wrap(
        key: clave,
        spacing: tokens.espacioLg,
        runSpacing: tokens.espacioSm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          muestra(TipoEventoAgenda.confirmado, 'Confirmado (ocupa la agenda)'),
          muestra(
            TipoEventoAgenda.tentativo,
            'Tentativo (pendiente de anticipo o solicitud)',
          ),
          Row(
            key: claveAceptada,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Muestra(
                tipo: TipoEventoAgenda.tentativo,
                radio: tokens.radioSm,
                aceptada: true,
              ),
              SizedBox(width: tokens.espacioXs),
              Flexible(
                child: Text(
                  'Aceptada, falta crear el pedido',
                  style: textos.bodySmall,
                ),
              ),
            ],
          ),
          if (mostrarEntregados)
            muestra(TipoEventoAgenda.entregado, 'Entregado'),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppColors.primario,
              ),
              SizedBox(width: tokens.espacioXs),
              Flexible(
                child: Text(
                  'Varios trabajos confirmados el mismo día',
                  style: textos.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Rectángulo de muestra de un tipo para la leyenda.
class _Muestra extends StatelessWidget {
  const _Muestra({
    required this.tipo,
    required this.radio,
    this.aceptada = false,
  });

  final TipoEventoAgenda tipo;
  final double radio;

  /// Tentativo de una solicitud aceptada sin pedido (borde azul).
  final bool aceptada;

  @override
  Widget build(BuildContext context) {
    final caja = Container(
      width: 28,
      height: 16,
      decoration: BoxDecoration(
        color: switch (tipo) {
          TipoEventoAgenda.confirmado => AppColors.complementario,
          TipoEventoAgenda.tentativo => AppColors.secundario.withValues(
            alpha: 0.45,
          ),
          TipoEventoAgenda.entregado => AppColors.fondo,
        },
        borderRadius: BorderRadius.circular(radio),
        border: tipo == TipoEventoAgenda.entregado
            ? Border.all(color: AppColors.borde)
            : null,
      ),
    );
    return switch (tipo) {
      TipoEventoAgenda.tentativo => CustomPaint(
        foregroundPainter: BordeDiscontinuo(
          color: aceptada ? AppColors.complementario : AppColors.primario,
          radio: radio,
        ),
        child: caja,
      ),
      TipoEventoAgenda.entregado => Opacity(opacity: 0.7, child: caja),
      TipoEventoAgenda.confirmado => caja,
    };
  }
}

/// Icono de cruce en un día con varios confirmados (los cruces los decide
/// el servidor; aquí solo se marca el día con más de un trabajo).
class IndicadorCruce extends StatelessWidget {
  const IndicadorCruce({required this.dia, super.key});

  final DateTime dia;

  static ValueKey<String> clave(DateTime dia) =>
      ValueKey('agenda-cruce-${Dia.aApi(dia)}');

  @override
  Widget build(BuildContext context) => Tooltip(
    key: clave(dia),
    message: 'Varios trabajos confirmados este día',
    child: const Icon(
      Icons.warning_amber_rounded,
      size: 16,
      color: AppColors.primario,
    ),
  );
}

/// Número de confirmados que se dibujan en un día.
bool variosConfirmados(List<EventoAgenda> delDia) =>
    delDia.where((e) => e.tipo == TipoEventoAgenda.confirmado).length > 1;

/// Detalle de un evento con enlace al pedido o a la solicitud.
class DialogoEventoAgenda extends StatelessWidget {
  const DialogoEventoAgenda({required this.evento, super.key});

  final EventoAgenda evento;

  static const claveTipo = ValueKey('evento-tipo');
  static const claveVerPedido = ValueKey('evento-ver-pedido');
  static const claveVerSolicitud = ValueKey('evento-ver-solicitud');
  static const claveCerrar = ValueKey('evento-cerrar');

  static Future<void> abrir(BuildContext context, EventoAgenda evento) =>
      CfDialog.mostrar<void>(
        context,
        builder: (_) => DialogoEventoAgenda(evento: evento),
      );

  void _ir(BuildContext context, String ruta) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.go(ruta);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final e = evento;
    final dias = e.duracionEstimadaDias;
    final pedido = e.pedidoId;
    final solicitud = e.solicitudId;
    return CfDialog(
      titulo: e.nombreServicio,
      subtitulo: e.clienteNombre,
      anchoMaximo: 520,
      acciones: [
        CfButton(
          key: claveCerrar,
          label: 'Cerrar',
          variant: CfButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (pedido != null)
          CfButton(
            key: claveVerPedido,
            label: 'Ver pedido',
            icon: Icons.assignment_outlined,
            onPressed: () => _ir(context, Rutas.pedido(pedido)),
          )
        else if (solicitud != null)
          CfButton(
            key: claveVerSolicitud,
            label: 'Ver solicitud',
            icon: Icons.mark_email_unread_outlined,
            onPressed: () => _ir(context, Rutas.solicitud(solicitud)),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: CfTag(
              key: claveTipo,
              label: e.tipo.etiqueta,
              rounded: true,
              severity: switch (e.tipo) {
                TipoEventoAgenda.confirmado => CfTagSeverity.success,
                TipoEventoAgenda.tentativo => CfTagSeverity.primary,
                TipoEventoAgenda.entregado => CfTagSeverity.neutral,
              },
            ),
          ),
          SizedBox(height: tokens.espacioMd),
          if (e.motivoTentativo != null) ...[
            CfMessage(
              title: 'Tentativo: todavía no ocupa la agenda',
              text: e.motivoTentativo!,
            ),
            SizedBox(height: tokens.espacioMd),
          ],
          DatosTarjeta(
            filas: [
              ('Servicio', e.nombreServicio),
              ('Cliente', e.clienteNombre),
              (
                e.fechaInicio == e.fechaFin ? 'Fecha' : 'Fechas',
                e.fechaInicio == e.fechaFin
                    ? Dia.formato(e.fechaInicio)
                    : 'Del ${Dia.formato(e.fechaInicio)} al '
                          '${Dia.formato(e.fechaFin)}',
              ),
              if (dias != null)
                ('Duración', dias == 1 ? '1 día' : '$dias días'),
              (
                e.origen == OrigenEventoAgenda.pedido
                    ? 'Estado del pedido'
                    : 'Estado de la solicitud',
                e.estadoLegible,
              ),
              if (e.anticipoConfirmado != null)
                (
                  'Anticipo',
                  e.anticipoConfirmado! ? 'Confirmado' : 'Pendiente',
                ),
            ],
          ),
        ],
      ),
    );
  }
}
