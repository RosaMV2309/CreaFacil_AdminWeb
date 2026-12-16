import 'dart:async';

import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/agenda/domain/agenda.dart';
import 'package:creafacil_admin/features/agenda/presentation/widgets/aviso_agenda.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/pagos/domain/pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/bandeja_pagos_tab.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/dialogo_registrar_pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/dialogo_revisar_pago.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/tarjeta_pagos_pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/pedido_detalle_page.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_convertir_pedido.dart';
import 'package:creafacil_admin/features/pedidos/presentation/widgets/dialogo_editar_pedido.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitud_detalle_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/agenda_falso.dart';
import '../../helpers/cotizaciones_falso.dart';
import '../../helpers/montar_fase4.dart';
import '../../helpers/pagos_falso.dart';
import '../../helpers/pedidos_falso.dart';
import '../../helpers/solicitudes_falso.dart';

/// Avisos de cruces de agenda (5.2) [RF-17][RF-18][RN-04]: informativos,
/// nunca bloquean. Los cruces los calcula el servidor.
void main() {
  String rutaActual(ProviderContainer c) =>
      c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

  Finder mensajeDe(Finder f) =>
      find.descendant(of: f, matching: find.byType(CfMessage));

  Finder textoBoton(Key clave, String texto) =>
      find.descendant(of: find.byKey(clave), matching: find.text(texto));

  group('Convertir en pedido (RF-17, RF-18)', () {
    Future<
      ({
        ProviderContainer c,
        RepositorioAgendaFalso agenda,
        RepositorioPedidosFalso pedidos,
      })
    >
    abrir(WidgetTester tester, AvisoAgenda aviso) async {
      final agenda = RepositorioAgendaFalso(aviso: aviso);
      final pedidos = RepositorioPedidosFalso()..avisoAgenda = aviso;
      final c = await montarFase4(
        tester,
        ruta: Rutas.solicitud('s1'),
        solicitudes: RepositorioSolicitudesFalso([
          solicitudPrueba(
            cotizacion: cotizacionPrueba(
              estado: EstadoCotizacion.aceptada,
              precioFinal: '45.00',
            ),
          ),
        ]),
        pedidos: pedidos,
        agenda: agenda,
      );
      await pulsar(tester, find.byKey(SolicitudDetallePage.claveConvertir));
      return (c: c, agenda: agenda, pedidos: pedidos);
    }

    testWidgets('con conflicto: avisa al elegir fechas y no bloquea', (
      tester,
    ) async {
      final r = await abrir(tester, avisoConConflicto(conTentativo: true));
      // Sin fechas completas no se consulta.
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      expect(r.agenda.llamadas, isEmpty);

      await escribir(tester, DialogoConvertirPedido.claveEntrega, '16/12/2026');
      expect(r.agenda.llamadas, ['comprobar:2026-12-15:2026-12-16:-']);
      final aviso = find.byKey(ComprobacionAgenda.claveAviso);
      expect(aviso, findsOneWidget);
      for (final texto in [
        'Las fechas se cruzan con otros trabajos',
        'Mural infantil · Beatriz',
        '14/12/2026 – 16/12/2026',
        'se cruza: 15/12/2026 – 16/12/2026, 2 días',
        'Tentativos (todavía no ocupan la agenda):',
        'Piñata · Carla',
        textoNoBloquea,
      ]) {
        expect(
          find.descendant(of: aviso, matching: find.textContaining(texto)),
          findsOneWidget,
          reason: texto,
        );
      }
      final mensaje = tester.widget<CfMessage>(mensajeDe(aviso));
      expect(mensaje.severity, CfMessageSeverity.warning);
      expect(
        textoBoton(
          DialogoConvertirPedido.claveConfirmar,
          'Registrar igualmente',
        ),
        findsOneWidget,
      );

      // Sin bucles: las mismas fechas no vuelven a consultar.
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '16/12/2026');
      expect(r.agenda.llamadas, hasLength(1));

      // No bloquea: se registra y el detalle muestra el avisoAgenda.
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(r.pedidos.cuerpos, hasLength(1));
      expect(rutaActual(r.c), Rutas.pedido('p1'));
      final tras = find.byKey(PedidoDetallePage.claveAvisoAgenda);
      expect(tras, findsOneWidget);
      expect(
        find.descendant(
          of: tras,
          matching: find.textContaining('Puedes registrarlo igualmente'),
        ),
        findsOneWidget,
      );
      await pulsar(
        tester,
        find.descendant(of: tras, matching: find.byTooltip('Cerrar')),
      );
      expect(tras, findsNothing);
    });

    testWidgets('sin conflicto: lo indica y el detalle no avisa', (
      tester,
    ) async {
      final r = await abrir(tester, AvisoAgenda.sinCruces);
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '18/12/2026');
      expect(find.byKey(ComprobacionAgenda.claveSinCruces), findsOneWidget);
      expect(find.byKey(ComprobacionAgenda.claveAviso), findsNothing);
      expect(
        textoBoton(DialogoConvertirPedido.claveConfirmar, 'Crear pedido'),
        findsOneWidget,
      );

      // Fechas que dejan de ser válidas: se limpia sin consultar.
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '14/12/2026');
      expect(find.byKey(ComprobacionAgenda.claveSinCruces), findsNothing);
      expect(r.agenda.llamadas, hasLength(1));

      await escribir(tester, DialogoConvertirPedido.claveEntrega, '18/12/2026');
      expect(r.agenda.llamadas, hasLength(2));
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(rutaActual(r.c), Rutas.pedido('p1'));
      expect(find.byKey(PedidoDetallePage.claveAvisoAgenda), findsNothing);
    });

    testWidgets('solo tentativos: información, sin cambiar el botón', (
      tester,
    ) async {
      await abrir(tester, avisoSoloTentativos());
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '16/12/2026');
      final aviso = find.byKey(ComprobacionAgenda.claveAviso);
      expect(
        tester.widget<CfMessage>(mensajeDe(aviso)).severity,
        CfMessageSeverity.info,
      );
      expect(
        find.descendant(
          of: aviso,
          matching: find.textContaining('No ocupan todavía la agenda.'),
        ),
        findsOneWidget,
      );
      expect(
        textoBoton(DialogoConvertirPedido.claveConfirmar, 'Crear pedido'),
        findsOneWidget,
      );
    });

    testWidgets('error al comprobar: avisa y deja guardar', (tester) async {
      final r = await abrir(tester, AvisoAgenda.sinCruces);
      r.agenda.errorComprobar = const ApiException(
        tipo: TipoErrorApi.sinConexion,
        codigo: 'SIN_CONEXION',
        mensaje: 'No hay conexión con el servidor.',
      );
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '16/12/2026');
      expect(find.byKey(ComprobacionAgenda.claveError), findsOneWidget);
      await pulsar(tester, find.byKey(DialogoConvertirPedido.claveConfirmar));
      expect(r.pedidos.cuerpos, hasLength(1));
    });

    testWidgets('400 al comprobar: lo explican los campos', (tester) async {
      final r = await abrir(tester, AvisoAgenda.sinCruces);
      r.agenda.errorComprobar = validacion('fechaInicio', 'Fecha no válida');
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await escribir(tester, DialogoConvertirPedido.claveEntrega, '16/12/2026');
      expect(find.byKey(ComprobacionAgenda.claveError), findsNothing);
      expect(find.byKey(ComprobacionAgenda.claveAviso), findsNothing);
    });

    testWidgets('muestra «Comprobando…» y descarta respuestas atrasadas', (
      tester,
    ) async {
      final r = await abrir(tester, avisoConConflicto());
      final espera = Completer<void>();
      r.agenda.espera = espera.future;
      await escribir(tester, DialogoConvertirPedido.claveInicio, '15/12/2026');
      await tester.enterText(
        campoDe(DialogoConvertirPedido.claveEntrega),
        '16/12/2026',
      );
      await tester.pump();
      expect(find.byKey(ComprobacionAgenda.claveComprobando), findsOneWidget);
      // Cambian las fechas antes de la respuesta: la primera se descarta.
      await tester.enterText(
        campoDe(DialogoConvertirPedido.claveEntrega),
        '14/12/2026',
      );
      await tester.pump();
      espera.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(ComprobacionAgenda.claveAviso), findsNothing);
      expect(r.agenda.llamadas, hasLength(1));
    });
  });

  group('Editar fechas del pedido (RF-17, RN-04)', () {
    Future<({RepositorioAgendaFalso agenda, RepositorioPedidosFalso pedidos})>
    abrir(WidgetTester tester, AvisoAgenda aviso) async {
      final agenda = RepositorioAgendaFalso(aviso: aviso);
      final pedidos = RepositorioPedidosFalso([pedidoPrueba()])
        ..avisoAgenda = aviso;
      await montarFase4(
        tester,
        ruta: Rutas.pedido('p1'),
        pedidos: pedidos,
        agenda: agenda,
      );
      await pulsar(tester, find.byKey(PedidoDetallePage.claveEditar));
      return (agenda: agenda, pedidos: pedidos);
    }

    testWidgets('con conflicto: excluye el propio pedido y no bloquea', (
      tester,
    ) async {
      final r = await abrir(tester, avisoConConflicto());
      // Con las fechas guardadas no se consulta.
      expect(r.agenda.llamadas, isEmpty);
      await escribir(tester, DialogoEditarPedido.claveEntrega, '22/12/2026');
      expect(r.agenda.llamadas, ['comprobar:2026-12-15:2026-12-22:p1']);
      expect(find.byKey(ComprobacionAgenda.claveAviso), findsOneWidget);
      expect(find.textContaining(textoNoBloquea), findsOneWidget);
      expect(
        textoBoton(DialogoEditarPedido.claveGuardar, 'Guardar igualmente'),
        findsOneWidget,
      );

      // Volver a las fechas guardadas limpia el aviso sin consultar.
      await escribir(tester, DialogoEditarPedido.claveEntrega, '20/12/2026');
      expect(find.byKey(ComprobacionAgenda.claveAviso), findsNothing);
      expect(r.agenda.llamadas, hasLength(1));

      await escribir(tester, DialogoEditarPedido.claveEntrega, '22/12/2026');
      expect(r.agenda.llamadas, hasLength(2));
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(r.pedidos.llamadas, contains('editar:p1'));
      expect(find.byKey(DialogoEditarPedido.claveGuardar), findsNothing);
      expect(find.byKey(PedidoDetallePage.claveAvisoAgenda), findsOneWidget);
      expect(find.text('Pedido actualizado'), findsOneWidget);
    });

    testWidgets('sin conflicto: guarda sin aviso de agenda', (tester) async {
      await abrir(tester, AvisoAgenda.sinCruces);
      await escribir(tester, DialogoEditarPedido.claveInicio, '16/12/2026');
      expect(find.byKey(ComprobacionAgenda.claveSinCruces), findsOneWidget);
      await pulsar(tester, find.byKey(DialogoEditarPedido.claveGuardar));
      expect(find.byKey(PedidoDetallePage.claveAvisoAgenda), findsNothing);
      expect(find.text('Pedido actualizado'), findsOneWidget);
    });
  });

  group('Anticipo (RN-06 propuesta, RN-04)', () {
    testWidgets('registrar anticipo en efectivo muestra el avisoAgenda', (
      tester,
    ) async {
      final pagos = RepositorioPagosFalso(
        pagosPedido: {'p1': pagoPedidoPrueba()},
      )..avisoAgenda = avisoConConflicto();
      await montarFase4(
        tester,
        ruta: Rutas.pedido('p1'),
        pagos: pagos,
        pedidos: RepositorioPedidosFalso([pedidoPrueba()]),
      );
      await pulsar(tester, find.byKey(TarjetaPagosPedido.claveEfectivo));
      await escribir(tester, DialogoRegistrarPago.claveFecha, '10/12/2026');
      await pulsar(tester, find.byKey(DialogoRegistrarPago.claveGuardar));
      expect(find.text('Se registró el efectivo recibido.'), findsOneWidget);
      final aviso = find.byKey(TarjetaPagosPedido.claveAvisoAgenda);
      expect(aviso, findsOneWidget);
      expect(
        find.descendant(
          of: aviso,
          matching: find.textContaining('Mural infantil · Beatriz'),
        ),
        findsOneWidget,
      );
      await pulsar(
        tester,
        find.descendant(of: aviso, matching: find.byTooltip('Cerrar')),
      );
      expect(aviso, findsNothing);
    });

    testWidgets('confirmar anticipo en la bandeja muestra el avisoAgenda', (
      tester,
    ) async {
      final pagos = RepositorioPagosFalso(bandeja: [bandejaPrueba()])
        ..avisoAgenda = avisoConConflicto();
      await montarFase4(tester, ruta: Rutas.pagos, pagos: pagos);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveConfirmar));
      expect(find.text('El pago quedó confirmado.'), findsOneWidget);
      final aviso = find.byKey(BandejaPagosTab.claveAvisoAgenda);
      expect(aviso, findsOneWidget);
      expect(
        tester.widget<CfMessage>(mensajeDe(aviso)).severity,
        CfMessageSeverity.warning,
      );
      await pulsar(
        tester,
        find.descendant(of: aviso, matching: find.byTooltip('Cerrar')),
      );
      expect(aviso, findsNothing);
    });

    testWidgets('confirmar un saldo no trae aviso de agenda', (tester) async {
      final pagos = RepositorioPagosFalso(
        bandeja: [bandejaPrueba(tipo: TipoPago.saldo)],
      )..avisoAgenda = avisoConConflicto();
      await montarFase4(tester, ruta: Rutas.pagos, pagos: pagos);
      await pulsar(tester, find.byKey(BandejaPagosTab.claveRevisar('g1')));
      await pulsar(tester, find.byKey(DialogoRevisarPago.claveConfirmar));
      expect(find.byKey(BandejaPagosTab.claveAvisoAgenda), findsNothing);
    });
  });
}
