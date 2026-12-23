import 'package:creafacil_admin/app.dart';
import 'package:creafacil_admin/core/enlaces/enlaces.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/estado_api/presentation/estado_api_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'agenda_falso.dart';
import 'api_falsa.dart';
import 'avisos_falso.dart';
import 'catalogo_falso.dart';
import 'cotizaciones_falso.dart';
import 'envolver.dart';
import 'pagos_falso.dart';
import 'pedidos_falso.dart';
import 'precios_falso.dart';
import 'sesion_falsa.dart';
import 'solicitudes_falso.dart';

/// Abridor de enlaces que solo los registra.
class AbridorFalso implements AbridorEnlaces {
  final abiertos = <Uri>[];

  @override
  Future<bool> abrir(Uri enlace) async {
    abiertos.add(enlace);
    return true;
  }
}

/// Monta el panel con repositorios en memoria y navega a [ruta].
Future<ProviderContainer> montarFase4(
  WidgetTester tester, {
  required String ruta,
  RepositorioSolicitudesFalso? solicitudes,
  RepositorioPedidosFalso? pedidos,
  RepositorioCotizacionesFalso? cotizaciones,
  RepositorioPagosFalso? pagos,
  RepositorioAgendaFalso? agenda,
  RepositorioAvisosFalso? avisos,
  AbridorFalso? abridor,
  double ancho = 1280,
  double alto = 2600,
}) async {
  fijarVentana(tester, ancho, alto);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        estadoApiRepositoryProvider.overrideWithValue(
          RepositorioEstadoApiFalso(() async => estadoConectado),
        ),
        ...sesionSimulada(almacen: AlmacenSesionMemoria(sesionPrueba())),
        ...catalogoSimulado(),
        ...preciosSimulados(),
        ...cotizacionesSimuladas(cotizaciones),
        ...solicitudesSimuladas(solicitudes),
        ...pedidosSimulados(pedidos),
        ...pagosSimulados(pagos),
        ...agendaSimulada(agenda),
        ...avisosSimulados(avisos),
        abridorEnlacesProvider.overrideWithValue(abridor ?? AbridorFalso()),
      ],
      child: const CreaFacilAdminApp(),
    ),
  );
  await tester.pumpAndSettle();
  final contenedor = ProviderScope.containerOf(
    tester.element(find.byType(CreaFacilAdminApp)),
  );
  contenedor.read(appRouterProvider).go(ruta);
  await tester.pumpAndSettle();
  return contenedor;
}

Future<void> pulsar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder campoDe(Key clave) =>
    find.descendant(of: find.byKey(clave), matching: find.byType(TextField));

Future<void> escribir(WidgetTester tester, Key clave, String texto) async {
  await tester.ensureVisible(find.byKey(clave));
  await tester.enterText(campoDe(clave), texto);
  await tester.pumpAndSettle();
}

Finder dentroDe(Key clave, String texto) => find.descendant(
  of: find.byKey(clave),
  matching: find.textContaining(texto),
);
