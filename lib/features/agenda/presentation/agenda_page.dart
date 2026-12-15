import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/cf_components.dart';
import '../../../core/fechas/dia.dart';
import '../../../core/network/red.dart';
import '../../../core/theme/app_colors.dart';
import '../../catalogo/presentation/widgets/comunes_catalogo.dart';
import '../domain/agenda.dart';
import 'agenda_providers.dart';
import 'widgets/evento_agenda.dart';

/// Agenda de trabajos [RF-15][RF-19][RN-03][RNF-05]: calendario mensual en
/// tableta y escritorio, lista agrupada por día en móvil. Los tipos
/// (confirmado, tentativo, entregado) y los contadores vienen del servidor.
class AgendaPage extends ConsumerWidget {
  const AgendaPage({super.key});

  static const claveAnterior = ValueKey('agenda-anterior');
  static const claveSiguiente = ValueKey('agenda-siguiente');
  static const claveHoy = ValueKey('agenda-hoy');
  static const claveMes = ValueKey('agenda-mes');
  static const claveEntregados = ValueKey('agenda-entregados');
  static const claveActualizar = ValueKey('agenda-actualizar');
  static const claveResumen = ValueKey('agenda-resumen');
  static const claveCalendario = ValueKey('agenda-calendario');
  static const claveLista = ValueKey('agenda-lista');
  static const claveVacia = ValueKey('agenda-vacia');
  static const claveModo = ValueKey('agenda-modo');

  static ValueKey<String> claveContador(String tipo) =>
      ValueKey('agenda-contador-$tipo');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final vista = ref.watch(vistaAgendaProvider);
    final control = ref.read(vistaAgendaProvider.notifier);
    final consulta = vista.consulta;
    final estado = ref.watch(agendaProvider(consulta));
    final agenda = estado.value;

    final navegacion = Wrap(
      spacing: tokens.espacioSm,
      runSpacing: tokens.espacioSm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CfButton(
          key: claveAnterior,
          label: 'Anterior',
          icon: Icons.chevron_left_rounded,
          variant: CfButtonVariant.outlined,
          tooltip: 'Mes anterior',
          onPressed: control.anterior,
        ),
        CfButton(
          key: claveHoy,
          label: 'Hoy',
          icon: Icons.today_rounded,
          variant: CfButtonVariant.secondary,
          onPressed: control.hoy,
        ),
        CfButton(
          key: claveSiguiente,
          label: 'Siguiente',
          icon: Icons.chevron_right_rounded,
          variant: CfButtonVariant.outlined,
          tooltip: 'Mes siguiente',
          onPressed: control.siguiente,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.espacioSm),
          child: Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              TextosCalendario.mes(vista.mes),
              key: claveMes,
              style: textos.titleLarge?.copyWith(
                color: AppColors.complementario,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );

    final entregados = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: CheckboxListTile(
        key: claveEntregados,
        value: vista.incluirEntregados,
        contentPadding: EdgeInsets.zero,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: AppColors.primario,
        title: const Text('Mostrar entregados'),
        onChanged: (v) => control.mostrarEntregados(mostrar: v ?? false),
      ),
    );

    final List<Widget> cuerpo;
    if (estado.hasError && !estado.isLoading) {
      final error = estado.error;
      cuerpo = [
        CfErrorState(
          title: 'No se pudo cargar la agenda',
          message: error is ApiException ? error.mensaje : null,
          onRetry: () => ref.invalidate(agendaProvider(consulta)),
        ),
      ];
    } else if (agenda == null) {
      cuerpo = const [Center(child: CfSpinner(label: 'Cargando la agenda…'))];
    } else {
      cuerpo = [
        _Resumen(agenda: agenda, mostrarEntregados: vista.incluirEntregados),
        SizedBox(height: tokens.espacioMd),
        CfMessage(
          key: claveModo,
          text: agenda.exigeAnticipo
              ? 'Un pedido ocupa la agenda cuando su anticipo está '
                    'confirmado; mientras tanto se muestra como tentativo.'
              : 'Todos los pedidos activos ocupan la agenda; las solicitudes '
                    'pendientes se muestran como tentativas.',
        ),
        SizedBox(height: tokens.espacioLg),
        LayoutBuilder(
          builder: (context, r) => r.maxWidth < 600
              ? _ListaPorDia(agenda: agenda, mes: vista.mes)
              : _Calendario(agenda: agenda, consulta: consulta, mes: vista.mes),
        ),
      ];
    }

    return PaginaCatalogo(
      children: [
        EncabezadoCatalogo(
          titulo: 'Agenda',
          descripcion:
              'Trabajos confirmados y tentativos del mes. Los avisos de '
              'cruce son informativos: decides tú.',
          accion: CfButton(
            key: claveActualizar,
            label: 'Actualizar',
            icon: Icons.refresh_rounded,
            variant: CfButtonVariant.outlined,
            onPressed: estado.isLoading
                ? null
                : () => ref.invalidate(agendaProvider(consulta)),
          ),
        ),
        SizedBox(height: tokens.espacioLg),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: tokens.espacioLg,
          runSpacing: tokens.espacioSm,
          children: [navegacion, entregados],
        ),
        SizedBox(height: tokens.espacioMd),
        LeyendaAgenda(mostrarEntregados: vista.incluirEntregados),
        SizedBox(height: tokens.espacioLg),
        ...cuerpo,
      ],
    );
  }
}

/// Contadores del servidor.
class _Resumen extends StatelessWidget {
  const _Resumen({required this.agenda, required this.mostrarEntregados});

  final Agenda agenda;
  final bool mostrarEntregados;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final r = agenda.resumen;
    Widget cifra(String tipo, String titulo, int valor) => ConstrainedBox(
      key: AgendaPage.claveContador(tipo),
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
              '$valor',
              style: textos.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
    return Wrap(
      key: AgendaPage.claveResumen,
      spacing: tokens.espacioMd,
      runSpacing: tokens.espacioMd,
      children: [
        cifra('confirmados', 'Confirmados', r.confirmados),
        cifra('tentativos', 'Tentativos', r.tentativos),
        if (mostrarEntregados) cifra('entregados', 'Entregados', r.entregados),
      ],
    );
  }
}

/// Calendario mensual (tableta y escritorio).
class _Calendario extends StatelessWidget {
  const _Calendario({
    required this.agenda,
    required this.consulta,
    required this.mes,
  });

  final Agenda agenda;
  final ConsultaAgenda consulta;
  final DateTime mes;

  static const maximoPorCelda = 3;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final dias = consulta.diasDelRango;
    final semanas = [
      for (var i = 0; i < dias.length; i += 7) dias.sublist(i, i + 7),
    ];
    return Column(
      key: AgendaPage.claveCalendario,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (agenda.eventos.isEmpty) ...[
          const CfMessage(
            key: AgendaPage.claveVacia,
            title: 'Sin trabajos en este mes',
            text: 'No hay pedidos ni solicitudes con fechas en este periodo.',
          ),
          SizedBox(height: tokens.espacioMd),
        ],
        Container(
          decoration: BoxDecoration(
            color: AppColors.blanco,
            borderRadius: BorderRadius.circular(tokens.radioLg),
            border: Border.all(color: AppColors.borde),
            boxShadow: tokens.sombra,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ColoredBox(
                color: AppColors.complementario,
                child: Row(
                  children: [
                    for (final d in TextosCalendario.diasCortos)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: tokens.espacioSm,
                          ),
                          child: Text(
                            d,
                            textAlign: TextAlign.center,
                            style: textos.labelMedium?.copyWith(
                              color: AppColors.blanco,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (final semana in semanas)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final dia in semana)
                        Expanded(
                          child: _Celda(
                            dia: dia,
                            delMes: dia.month == mes.month,
                            eventos: agenda.delDia(dia),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Celda extends ConsumerWidget {
  const _Celda({
    required this.dia,
    required this.delMes,
    required this.eventos,
  });

  final DateTime dia;
  final bool delMes;
  final List<EventoAgenda> eventos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final hoy = Dia.de(ref.watch(relojProvider)());
    final esHoy = dia == hoy;
    final visibles = eventos.take(_Calendario.maximoPorCelda).toList();
    final ocultos = eventos.length - visibles.length;
    return Container(
      key: ValueKey('agenda-dia-${Dia.aApi(dia)}'),
      constraints: const BoxConstraints(minHeight: 112),
      padding: EdgeInsets.all(tokens.espacioXs),
      decoration: BoxDecoration(
        color: delMes ? AppColors.blanco : AppColors.fondo,
        border: Border.all(color: AppColors.borde, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: esHoy
                    ? BoxDecoration(
                        color: AppColors.primario,
                        borderRadius: BorderRadius.circular(999),
                      )
                    : null,
                child: Text(
                  '${dia.day}',
                  style: textos.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: esHoy
                        ? AppColors.blanco
                        : (delMes
                              ? AppColors.texto
                              : AppColors.texto.withValues(alpha: 0.55)),
                  ),
                ),
              ),
              const Spacer(),
              if (variosConfirmados(eventos)) IndicadorCruce(dia: dia),
            ],
          ),
          SizedBox(height: tokens.espacioXs),
          for (final e in visibles)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: ChipEvento(
                key: ChipEvento.clave(e),
                evento: e,
                onTap: () => DialogoEventoAgenda.abrir(context, e),
              ),
            ),
          if (ocultos > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: ValueKey('agenda-mas-${Dia.aApi(dia)}'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 24),
                  foregroundColor: AppColors.complementario,
                ),
                onPressed: () => _DialogoDia.abrir(context, dia, eventos),
                child: Text('+$ocultos más', style: textos.labelSmall),
              ),
            ),
        ],
      ),
    );
  }
}

/// Todos los eventos de un día (cuando no caben en la celda).
class _DialogoDia extends StatelessWidget {
  const _DialogoDia({required this.dia, required this.eventos});

  final DateTime dia;
  final List<EventoAgenda> eventos;

  static Future<void> abrir(
    BuildContext context,
    DateTime dia,
    List<EventoAgenda> eventos,
  ) => CfDialog.mostrar<void>(
    context,
    builder: (_) => _DialogoDia(dia: dia, eventos: eventos),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    return CfDialog(
      titulo: TextosCalendario.dia(dia),
      anchoMaximo: 520,
      acciones: [
        CfButton(
          label: 'Cerrar',
          variant: CfButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in eventos)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.espacioSm),
              child: ChipEvento(
                evento: e,
                compacto: false,
                onTap: () => DialogoEventoAgenda.abrir(context, e),
              ),
            ),
        ],
      ),
    );
  }
}

/// Lista agrupada por día (móvil): solo los días del mes con trabajos.
class _ListaPorDia extends StatelessWidget {
  const _ListaPorDia({required this.agenda, required this.mes});

  final Agenda agenda;
  final DateTime mes;

  @override
  Widget build(BuildContext context) {
    final tokens = CfTokens.of(context);
    final textos = Theme.of(context).textTheme;
    final ultimo = DateTime(mes.year, mes.month + 1, 0).day;
    final grupos = [
      for (var d = 1; d <= ultimo; d++)
        if (agenda.delDia(DateTime(mes.year, mes.month, d)) case final eventos
            when eventos.isNotEmpty)
          (DateTime(mes.year, mes.month, d), eventos),
    ];
    if (grupos.isEmpty) {
      return const CfEmptyState(
        key: AgendaPage.claveVacia,
        title: 'Sin trabajos en este mes',
        message: 'No hay pedidos ni solicitudes con fechas en este periodo.',
        icon: Icons.event_busy_outlined,
      );
    }
    return Column(
      key: AgendaPage.claveLista,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (dia, eventos) in grupos) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  TextosCalendario.dia(dia),
                  style: textos.titleSmall?.copyWith(
                    color: AppColors.complementario,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (variosConfirmados(eventos)) IndicadorCruce(dia: dia),
            ],
          ),
          SizedBox(height: tokens.espacioXs),
          for (final e in eventos)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.espacioSm),
              child: ChipEvento(
                key: ChipEvento.clave(e, dia),
                evento: e,
                compacto: false,
                onTap: () => DialogoEventoAgenda.abrir(context, e),
              ),
            ),
          SizedBox(height: tokens.espacioMd),
        ],
      ],
    );
  }
}
