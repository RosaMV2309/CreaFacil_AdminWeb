import 'dart:async';

import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/core/theme/app_colors.dart';
import 'package:creafacil_admin/features/agenda/domain/agenda.dart';
import 'package:creafacil_admin/features/agenda/presentation/agenda_page.dart';
import 'package:creafacil_admin/features/agenda/presentation/widgets/evento_agenda.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agenda_falso.dart';
import '../../helpers/montar_fase4.dart';

/// Agenda del panel (5.2) [RF-15][RF-19][RN-03][RNF-05]. «Hoy» es el
/// 10/12/2026 (lunes 30/11 a domingo 03/01 en la cuadrícula).
void main() {
  final confirmado = eventoPrueba(
    pedidoId: 'p1',
    servicio: 'Mural infantil',
    cliente: 'Ana',
    inicio: DateTime(2026, 12, 14),
    fin: DateTime(2026, 12, 16),
  );
  final confirmado2 = eventoPrueba(
    pedidoId: 'p2',
    servicio: 'Decoración de fiesta',
    cliente: 'Beatriz',
    inicio: DateTime(2026, 12, 15),
    fin: DateTime(2026, 12, 15),
    duracion: 1,
  );
  final tentativoPedido = eventoPrueba(
    tipo: TipoEventoAgenda.tentativo,
    pedidoId: 'p3',
    servicio: 'Piñata',
    cliente: 'Carla',
    estado: 'PENDIENTE',
    inicio: DateTime(2026, 12, 20),
    fin: DateTime(2026, 12, 21),
    motivo: 'Pendiente de anticipo',
    duracion: 2,
    anticipo: false,
  );
  final tentativoSolicitud = eventoPrueba(
    tipo: TipoEventoAgenda.tentativo,
    pedidoId: null,
    solicitudId: 's1',
    servicio: 'Centro de mesa',
    cliente: 'Diana',
    estado: 'ENVIADA',
    inicio: DateTime(2026, 12, 22),
    motivo: 'Solicitud pendiente',
    duracion: null,
    anticipo: null,
  );
  final entregado = eventoPrueba(
    tipo: TipoEventoAgenda.entregado,
    pedidoId: 'p4',
    servicio: 'Letras gigantes',
    cliente: 'Elena',
    estado: 'ENTREGADO',
    inicio: DateTime(2026, 12, 3),
    fin: DateTime(2026, 12, 3),
  );

  RepositorioAgendaFalso repoCompleto() => RepositorioAgendaFalso(
    eventos: [
      entregado,
      confirmado,
      confirmado2,
      tentativoPedido,
      tentativoSolicitud,
    ],
  );

  Future<ProviderContainer> abrir(
    WidgetTester tester,
    RepositorioAgendaFalso repo, {
    double ancho = 1280,
  }) => montarFase4(tester, ruta: Rutas.agenda, agenda: repo, ancho: ancho);

  String rutaActual(ProviderContainer c) =>
      c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

  Finder contador(String tipo, String valor) => find.descendant(
    of: find.byKey(AgendaPage.claveContador(tipo)),
    matching: find.text(valor),
  );

  group('Calendario mensual (RF-15, RF-19)', () {
    testWidgets('mes actual, rango ≤ 93 días, tipos, leyenda y resumen', (
      tester,
    ) async {
      final repo = repoCompleto();
      await abrir(tester, repo);

      expect(find.text('Diciembre de 2026'), findsOneWidget);
      expect(repo.llamadas, ['obtener:2026-11-30:2027-01-03:false']);
      expect(repo.consultas.single.dias, lessThanOrEqualTo(93));
      expect(find.byKey(AgendaPage.claveCalendario), findsOneWidget);
      expect(find.byKey(LeyendaAgenda.clave), findsOneWidget);
      expect(find.text('Confirmado (ocupa la agenda)'), findsOneWidget);
      expect(
        find.text('Tentativo (pendiente de anticipo o solicitud)'),
        findsOneWidget,
      );
      expect(contador('confirmados', '2'), findsOneWidget);
      expect(contador('tentativos', '2'), findsOneWidget);
      expect(find.byKey(AgendaPage.claveContador('entregados')), findsNothing);
      expect(find.byKey(AgendaPage.claveModo), findsOneWidget);

      // Cada evento en los días que ocupa.
      expect(find.byKey(ChipEvento.clave(confirmado)), findsNWidgets(3));
      expect(find.byKey(ChipEvento.clave(tentativoPedido)), findsNWidgets(2));
      expect(find.byKey(ChipEvento.clave(tentativoSolicitud)), findsOneWidget);
      // Entregados ocultos por defecto.
      expect(find.byKey(ChipEvento.clave(entregado)), findsNothing);
      // Tentativo con etiqueta y borde discontinuo.
      expect(find.text('Tentativo · Piñata'), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(ChipEvento.clave(tentativoPedido)).first,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.foregroundPainter is BordeDiscontinuo,
          ),
        ),
        findsOneWidget,
      );
      // Indicador de cruce solo el día con dos confirmados.
      expect(
        find.byKey(IndicadorCruce.clave(DateTime(2026, 12, 15))),
        findsOneWidget,
      );
      expect(
        find.byKey(IndicadorCruce.clave(DateTime(2026, 12, 14))),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('«Mostrar entregados» los pide al servidor y los atenúa', (
      tester,
    ) async {
      final repo = repoCompleto();
      await abrir(tester, repo);
      await pulsar(tester, find.byKey(AgendaPage.claveEntregados));

      expect(repo.llamadas.last, 'obtener:2026-11-30:2027-01-03:true');
      expect(find.byKey(ChipEvento.clave(entregado)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ChipEvento.clave(entregado)),
          matching: find.byType(Opacity),
        ),
        findsOneWidget,
      );
      expect(contador('entregados', '1'), findsOneWidget);
      expect(find.text('Entregado'), findsOneWidget);
    });

    testWidgets('navegación: anterior, siguiente y hoy', (tester) async {
      final repo = repoCompleto();
      await abrir(tester, repo);

      await pulsar(tester, find.byKey(AgendaPage.claveSiguiente));
      expect(find.text('Enero de 2027'), findsOneWidget);
      expect(repo.llamadas.last, 'obtener:2026-12-28:2027-01-31:false');

      await pulsar(tester, find.byKey(AgendaPage.claveAnterior));
      await pulsar(tester, find.byKey(AgendaPage.claveAnterior));
      expect(find.text('Noviembre de 2026'), findsOneWidget);
      expect(repo.llamadas.last, 'obtener:2026-10-26:2026-12-06:false');
      // El 14/12 queda fuera de la cuadrícula de noviembre.
      expect(find.byKey(ChipEvento.clave(confirmado)), findsNothing);

      await pulsar(tester, find.byKey(AgendaPage.claveHoy));
      expect(find.text('Diciembre de 2026'), findsOneWidget);
      for (final c in repo.consultas) {
        expect(c.dias, lessThanOrEqualTo(ConsultaAgenda.rangoMaximoDias));
      }
    });

    testWidgets('detalle de un tentativo y enlace al pedido', (tester) async {
      final c = await abrir(tester, repoCompleto());
      await pulsar(tester, find.byKey(ChipEvento.clave(tentativoPedido)).first);

      expect(find.byType(DialogoEventoAgenda), findsOneWidget);
      expect(
        find.text('Tentativo: todavía no ocupa la agenda'),
        findsOneWidget,
      );
      expect(find.text('Pendiente de anticipo'), findsWidgets);
      expect(find.text('Del 20/12/2026 al 21/12/2026'), findsOneWidget);
      expect(find.text('Carla'), findsWidgets);
      expect(find.text('Pendiente'), findsWidgets);
      expect(find.text('2 días'), findsOneWidget);

      await pulsar(tester, find.byKey(DialogoEventoAgenda.claveVerPedido));
      expect(find.byType(DialogoEventoAgenda), findsNothing);
      expect(rutaActual(c), Rutas.pedido('p3'));
    });

    testWidgets('detalle de una solicitud y enlace a la solicitud', (
      tester,
    ) async {
      final c = await abrir(tester, repoCompleto());
      await pulsar(tester, find.byKey(ChipEvento.clave(tentativoSolicitud)));
      expect(find.text('Fecha:'), findsOneWidget);
      expect(find.text('22/12/2026'), findsOneWidget);
      expect(find.text('Estado de la solicitud:'), findsOneWidget);
      expect(find.text('Enviada'), findsOneWidget);
      expect(find.byKey(DialogoEventoAgenda.claveVerPedido), findsNothing);
      await pulsar(tester, find.byKey(DialogoEventoAgenda.claveVerSolicitud));
      expect(rutaActual(c), Rutas.solicitud('s1'));
    });

    testWidgets(
      'solicitud aceptada sin pedido: etiqueta, icono y borde propios (RF-19)',
      (tester) async {
        final aceptada = eventoPrueba(
          tipo: TipoEventoAgenda.tentativo,
          pedidoId: null,
          solicitudId: 's9',
          servicio: 'Mural escolar',
          cliente: 'Fernanda',
          estado: 'ACEPTADA',
          inicio: DateTime(2026, 12, 23),
          motivo: 'Aceptada, falta crear el pedido',
          codigo: CodigoTentativo.aceptadaSinPedido,
          duracion: null,
          anticipo: null,
        );
        await abrir(
          tester,
          RepositorioAgendaFalso(eventos: [tentativoSolicitud, aceptada]),
        );
        expect(find.byKey(LeyendaAgenda.claveAceptada), findsOneWidget);
        expect(find.text('Aceptada · Mural escolar'), findsOneWidget);
        expect(find.text('Tentativo · Centro de mesa'), findsOneWidget);
        final chip = find.byKey(ChipEvento.clave(aceptada));
        expect(
          find.descendant(
            of: chip,
            matching: find.byIcon(Icons.assignment_turned_in_outlined),
          ),
          findsOneWidget,
        );
        final borde = tester.widget<CustomPaint>(
          find.descendant(
            of: chip,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is CustomPaint && w.foregroundPainter is BordeDiscontinuo,
            ),
          ),
        );
        expect(
          (borde.foregroundPainter! as BordeDiscontinuo).color,
          AppColors.complementario,
        );
        await pulsar(tester, chip);
        expect(find.text('Aceptada, falta crear el pedido'), findsWidgets);
        expect(find.text('Aceptada'), findsWidgets);
      },
    );

    testWidgets('detalle de un confirmado y cerrar', (tester) async {
      await abrir(tester, repoCompleto());
      await pulsar(tester, find.byKey(ChipEvento.clave(confirmado2)));
      expect(find.text('Confirmado'), findsWidgets);
      expect(find.text('En proceso'), findsOneWidget);
      expect(find.text('1 día'), findsOneWidget);
      expect(find.text('Confirmado'), findsWidgets);
      await pulsar(tester, find.byKey(DialogoEventoAgenda.claveCerrar));
      expect(find.byType(DialogoEventoAgenda), findsNothing);
    });

    testWidgets('más de tres eventos en un día: «+N más»', (tester) async {
      final repo = RepositorioAgendaFalso(
        eventos: [
          for (var i = 1; i <= 4; i++)
            eventoPrueba(
              pedidoId: 'x$i',
              servicio: 'Trabajo $i',
              inicio: DateTime(2026, 12, 9),
              fin: DateTime(2026, 12, 9),
            ),
        ],
      );
      await abrir(tester, repo);
      await pulsar(tester, find.byKey(const ValueKey('agenda-mas-2026-12-09')));
      expect(find.text('Miércoles 9 de diciembre'), findsOneWidget);
      expect(find.text('Trabajo 4'), findsOneWidget);
      await pulsar(tester, find.text('Trabajo 4'));
      expect(find.byType(DialogoEventoAgenda), findsOneWidget);
    });

    testWidgets('modo sin anticipo (RN-03)', (tester) async {
      await abrir(tester, RepositorioAgendaFalso(exigeAnticipo: false));
      expect(
        find.textContaining('Todos los pedidos activos ocupan la agenda'),
        findsOneWidget,
      );
    });
  });

  group('Estados de carga', () {
    testWidgets('vacía', (tester) async {
      await abrir(tester, RepositorioAgendaFalso());
      expect(find.byKey(AgendaPage.claveVacia), findsOneWidget);
      expect(find.text('Sin trabajos en este mes'), findsOneWidget);
      expect(contador('confirmados', '0'), findsOneWidget);
    });

    testWidgets('error, reintentar y actualizar', (tester) async {
      final repo = RepositorioAgendaFalso(eventos: [confirmado])
        ..errorObtener = const ApiException(
          tipo: TipoErrorApi.servidor,
          codigo: 'ERROR',
          mensaje: 'Error del servidor.',
          estadoHttp: 500,
        );
      await abrir(tester, repo);
      expect(find.text('No se pudo cargar la agenda'), findsOneWidget);
      expect(find.text('Error del servidor.'), findsOneWidget);

      repo.errorObtener = null;
      await pulsar(tester, find.text('Reintentar'));
      expect(find.byKey(ChipEvento.clave(confirmado)), findsNWidgets(3));

      await pulsar(tester, find.byKey(AgendaPage.claveActualizar));
      expect(repo.llamadas.length, 3);
    });

    testWidgets('cargando al cambiar de mes', (tester) async {
      final repo = RepositorioAgendaFalso();
      await abrir(tester, repo);
      final espera = Completer<void>();
      repo.espera = espera.future;
      await tester.tap(find.byKey(AgendaPage.claveSiguiente));
      await tester.pump();
      expect(find.text('Cargando la agenda…'), findsOneWidget);
      espera.complete();
      await tester.pumpAndSettle();
      expect(find.text('Cargando la agenda…'), findsNothing);
      expect(find.text('Sin trabajos en este mes'), findsOneWidget);
    });
  });

  group('Adaptable (RNF-05)', () {
    testWidgets('móvil: lista agrupada por día y detalle', (tester) async {
      await abrir(tester, repoCompleto(), ancho: 375);
      expect(find.byKey(AgendaPage.claveCalendario), findsNothing);
      expect(find.byKey(AgendaPage.claveLista), findsOneWidget);
      expect(find.text('Lunes 14 de diciembre'), findsOneWidget);
      expect(find.text('Martes 15 de diciembre'), findsOneWidget);
      expect(
        find.byKey(IndicadorCruce.clave(DateTime(2026, 12, 15))),
        findsOneWidget,
      );
      expect(find.textContaining('Pendiente de anticipo'), findsWidgets);
      await pulsar(
        tester,
        find.byKey(ChipEvento.clave(confirmado, DateTime(2026, 12, 14))),
      );
      expect(find.byType(DialogoEventoAgenda), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('móvil vacía', (tester) async {
      await abrir(tester, RepositorioAgendaFalso(), ancho: 375);
      expect(find.text('Sin trabajos en este mes'), findsOneWidget);
    });

    for (final ancho in [375.0, 768.0, 1280.0]) {
      testWidgets('sin desbordes a ${ancho.toInt()} px', (tester) async {
        await abrir(tester, repoCompleto(), ancho: ancho);
        await pulsar(tester, find.byKey(AgendaPage.claveEntregados));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
