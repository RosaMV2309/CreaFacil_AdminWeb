import 'dart:async';

import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/avisos/data/avisos_repository_impl.dart';
import 'package:creafacil_admin/features/avisos/domain/avisos.dart';
import 'package:creafacil_admin/features/avisos/presentation/avisos_providers.dart';
import 'package:creafacil_admin/features/avisos/presentation/campana_avisos.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/pagos/presentation/pagos_providers.dart';
import 'package:creafacil_admin/features/pagos/presentation/widgets/dialogo_revisar_pago.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitud_detalle_page.dart';
import 'package:creafacil_admin/features/solicitudes/presentation/solicitudes_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/app_prueba.dart';
import '../../helpers/avisos_falso.dart';
import '../../helpers/montar_fase4.dart';
import '../../helpers/pagos_falso.dart';
import '../../helpers/solicitudes_falso.dart';

/// Avisos de la administradora (Backend PR #26) [RF-20][RNF-05].
void main() {
  final cuerpo = {
    'total': 2,
    'comprobantesPorRevisar': 1,
    'solicitudesPendientes': 1,
    'datos': [
      {
        'tipo': 'COMPROBANTE_POR_REVISAR',
        'titulo': 'Comprobante por revisar',
        'mensaje': 'Ana envió un comprobante.',
        'referenciaId': 'g1',
        'destino': {'tipo': 'PAGO', 'id': 'g1'},
        'creadaEn': '2026-12-22T15:30:00.000Z',
      },
      {
        'tipo': 'SOLICITUD_NUEVA',
        'titulo': 'Solicitud por responder',
        'mensaje': 'Beatriz pidió un mural.',
        'referenciaId': 's1',
        'destino': {'tipo': 'SOLICITUD', 'id': 's1'},
        'creadaEn': '2026-12-21T10:00:00.000Z',
      },
    ],
  };

  group('Datos', () {
    test('lee el resumen, los contadores y los destinos', () {
      final r = AvisosModelos.resumen(cuerpo);
      expect(r.total, 2);
      expect(r.comprobantesPorRevisar, 1);
      expect(r.solicitudesPendientes, 1);
      expect(r.disponible, isTrue);
      expect(r.avisos.first.tipo, TipoAviso.comprobantePorRevisar);
      expect(r.avisos.first.destino!.tipo, TipoDestinoAviso.pago);
      expect(r.avisos.last.tipo, TipoAviso.solicitudNueva);
      expect(r.avisos.last.destino!.tipo, TipoDestinoAviso.solicitud);
      expect(r.avisos.last.destino!.id, 's1');
      expect(r.avisos.first.creadaEn, DateTime.utc(2026, 12, 22, 15, 30));
    });

    test('tipos desconocidos y sin destino', () {
      final a = AvisosModelos.aviso({
        'tipo': 'NUEVO',
        'titulo': 't',
        'mensaje': 'm',
        'destino': null,
        'creadaEn': '2026-12-22T15:30:00.000Z',
      });
      expect(a.tipo, TipoAviso.otro);
      expect(a.destino, isNull);
      expect(TipoDestinoAviso.desdeApi('X'), TipoDestinoAviso.otro);
    });

    test('restantes, vacío y texto de la insignia', () {
      final r = resumenAvisos([avisoPrueba()], total: 5);
      expect(r.restantes, 4);
      expect(r.vacio, isFalse);
      expect(resumenAvisos(const []).vacio, isTrue);
      expect(resumenAvisos(const []).restantes, 0);
      expect(ResumenAvisos.noDisponible.disponible, isFalse);
      expect(CampanaAvisos.textoInsignia(7), '7');
      expect(CampanaAvisos.textoInsignia(120), '99+');
    });

    group('Repositorio HTTP', () {
      late AdaptadorHttpFalso adaptador;
      ApiClient cliente(int estado, Object cuerpo) {
        final dio = Dio();
        adaptador = AdaptadorHttpFalso(
          (_) async => respuestaJson(estado, cuerpo),
        );
        dio.httpClientAdapter = adaptador;
        return ApiClient(
          baseUrl: 'http://api.test/api/v1',
          proveedorToken: const ProveedorTokenSinSesion(),
          dio: dio,
        );
      }

      test('GET /admin/notificaciones?limite=20', () async {
        final r = await AvisosRepositoryImpl(cliente(200, cuerpo)).obtener();
        expect(r.total, 2);
        final p = adaptador.peticiones.single;
        expect(p.method, 'GET');
        expect(p.path, endsWith('/admin/notificaciones'));
        expect(p.queryParameters, {'limite': '20'});
      });

      test('respuesta con otra forma → error claro', () async {
        await expectLater(
          AvisosRepositoryImpl(cliente(200, {'total': 'x'})).obtener(),
          throwsA(isA<ApiException>()),
        );
      });

      test('404 de una API sin la ruta → ApiException noEncontrado', () async {
        await expectLater(
          AvisosRepositoryImpl(
            cliente(404, {
              'error': {'codigo': 'RUTA_NO_ENCONTRADA', 'mensaje': 'No.'},
            }),
          ).obtener(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.tipo,
              'tipo',
              TipoErrorApi.noEncontrado,
            ),
          ),
        );
      });
    });
  });

  group('Controlador', () {
    ProviderContainer contenedor(RepositorioAvisosFalso repo) {
      final c = ProviderContainer(overrides: avisosSimulados(repo));
      addTearDown(c.dispose);
      return c;
    }

    test('404 → no disponible (sin error)', () async {
      final repo = RepositorioAvisosFalso()
        ..error = const ApiException(
          tipo: TipoErrorApi.noEncontrado,
          codigo: 'RUTA_NO_ENCONTRADA',
          mensaje: 'La ruta no existe.',
          estadoHttp: 404,
        );
      final c = contenedor(repo);
      final sub = c.listen(avisosProvider, (_, _) {});
      addTearDown(sub.close);
      final r = await c.read(avisosProvider.future);
      expect(r.disponible, isFalse);
      expect(r.total, 0);
    });

    test('otro error se propaga', () async {
      final repo = RepositorioAvisosFalso()
        ..error = const ApiException(
          tipo: TipoErrorApi.servidor,
          codigo: 'ERROR_INTERNO',
          mensaje: 'Error del servidor.',
          estadoHttp: 500,
        );
      final c = contenedor(repo);
      final sub = c.listen(avisosProvider, (_, _) {});
      addTearDown(sub.close);
      await expectLater(
        c.read(avisosProvider.future),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('Campana', () {
    final campana = find.byKey(CampanaAvisos.claveBoton);
    final insignia = find.byKey(CampanaAvisos.claveInsignia);

    Future<void> abrir(WidgetTester tester) async {
      await tester.tap(campana);
      await tester.pumpAndSettle();
    }

    final dosAvisos = resumenAvisos([
      avisoPrueba(),
      avisoPrueba(
        tipo: TipoAviso.solicitudNueva,
        id: 's1',
        mensaje: 'Beatriz pidió un mural.',
      ),
    ], total: 3);

    for (final ancho in [1280.0, 390.0]) {
      testWidgets('insignia, contadores y lista (ancho $ancho)', (
        tester,
      ) async {
        await montarFase4(
          tester,
          ruta: Rutas.inicio,
          ancho: ancho,
          alto: 900,
          avisos: RepositorioAvisosFalso(dosAvisos),
        );
        expect(campana, findsOneWidget);
        expect(tester.widget<Text>(insignia).data, '3');

        await abrir(tester);
        expect(find.byKey(CampanaAvisos.clavePanel), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(CampanaAvisos.claveComprobantes),
            matching: find.text('1 comprobante por revisar'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(CampanaAvisos.claveSolicitudes),
            matching: find.text('1 solicitud por responder'),
          ),
          findsOneWidget,
        );
        expect(find.text('Comprobante por revisar'), findsOneWidget);
        expect(find.text('Solicitud por responder'), findsOneWidget);
        expect(find.textContaining('Beatriz pidió un mural.'), findsOneWidget);
        expect(find.text('Y 1 aviso más.'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Pulsar otra vez la campana cierra el panel.
        await abrir(tester);
        expect(find.byKey(CampanaAvisos.clavePanel), findsNothing);
      });
    }

    testWidgets('sin avisos: sin insignia y «No hay avisos»', (tester) async {
      await montarFase4(tester, ruta: Rutas.inicio, alto: 900);
      expect(insignia, findsNothing);
      await abrir(tester);
      expect(find.byKey(CampanaAvisos.claveVacio), findsOneWidget);
      expect(find.text('No hay avisos'), findsOneWidget);
    });

    testWidgets('404 (API sin la ruta): sin insignia ni error', (tester) async {
      final repo = RepositorioAvisosFalso()
        ..error = const ApiException(
          tipo: TipoErrorApi.noEncontrado,
          codigo: 'RUTA_NO_ENCONTRADA',
          mensaje: 'La ruta no existe.',
          estadoHttp: 404,
        );
      await montarFase4(tester, ruta: Rutas.inicio, alto: 900, avisos: repo);
      expect(insignia, findsNothing);
      await abrir(tester);
      expect(find.byKey(CampanaAvisos.claveError), findsNothing);
      expect(find.text('No hay avisos'), findsOneWidget);
    });

    testWidgets('error: mensaje discreto y «Reintentar»', (tester) async {
      final repo = RepositorioAvisosFalso()
        ..error = const ApiException(
          tipo: TipoErrorApi.sinConexion,
          codigo: 'SIN_CONEXION',
          mensaje: 'No se pudo conectar con el servidor.',
        );
      await montarFase4(tester, ruta: Rutas.inicio, alto: 900, avisos: repo);
      expect(insignia, findsNothing);
      await abrir(tester);
      expect(find.byKey(CampanaAvisos.claveError), findsOneWidget);
      expect(find.text('No se pudo conectar con el servidor.'), findsOneWidget);

      repo
        ..error = null
        ..resumen = resumenAvisos([avisoPrueba()]);
      await tester.tap(find.byKey(CampanaAvisos.claveReintentar));
      await tester.pumpAndSettle();
      expect(find.text('Comprobante por revisar'), findsOneWidget);
      expect(tester.widget<Text>(insignia).data, '1');
    });

    testWidgets('carga: indicador en el panel', (tester) async {
      final espera = Completer<void>();
      final repo = RepositorioAvisosFalso(resumenAvisos([avisoPrueba()]));
      await montarFase4(tester, ruta: Rutas.inicio, alto: 900, avisos: repo);
      repo.espera = espera.future;
      await tester.tap(campana);
      await tester.pump();
      await tester.pump();
      // Mientras refresca, conserva la lista anterior (sin parpadeo).
      expect(find.text('Comprobante por revisar'), findsOneWidget);
      espera.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('carga inicial: indicador de carga', (tester) async {
      final espera = Completer<void>();
      final repo = RepositorioAvisosFalso()..espera = espera.future;
      await montarFase4(tester, ruta: Rutas.inicio, alto: 900, avisos: repo);
      expect(insignia, findsNothing);
      await tester.tap(campana);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(CampanaAvisos.claveCargando), findsOneWidget);
      espera.complete();
      await tester.pumpAndSettle();
      expect(find.text('No hay avisos'), findsOneWidget);
    });

    testWidgets('refresco: al abrir, al navegar, con «Actualizar» y cada '
        'intervalo', (tester) async {
      final repo = RepositorioAvisosFalso(resumenAvisos([avisoPrueba()]));
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 900,
        avisos: repo,
      );
      final inicial = repo.llamadas;
      expect(inicial, greaterThanOrEqualTo(1));

      await abrir(tester);
      expect(repo.llamadas, inicial + 1);
      await tester.tap(find.byKey(CampanaAvisos.claveActualizar));
      await tester.pumpAndSettle();
      expect(repo.llamadas, inicial + 2);
      await abrir(tester); // cierra

      c.read(appRouterProvider).go(Rutas.pedidos);
      await tester.pumpAndSettle();
      expect(repo.llamadas, inicial + 3);

      // El temporizador de 60 s vuelve a pedirlos una sola vez.
      repo.resumen = resumenAvisos([avisoPrueba(), avisoPrueba(id: 'g2')]);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(repo.llamadas, inicial + 4);
      expect(tester.widget<Text>(insignia).data, '2');
    });

    testWidgets('SOLICITUD → detalle de la solicitud', (tester) async {
      final repo = RepositorioAvisosFalso(
        resumenAvisos([avisoPrueba(tipo: TipoAviso.solicitudNueva, id: 's1')]),
      );
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 900,
        avisos: repo,
        solicitudes: RepositorioSolicitudesFalso([solicitudPrueba()]),
      );
      await abrir(tester);
      await tester.tap(find.byKey(CampanaAvisos.claveAviso(0)));
      await tester.pumpAndSettle();
      expect(rutaActual(c), Rutas.solicitud('s1'));
      expect(find.byType(SolicitudDetallePage), findsOneWidget);
      expect(find.byKey(CampanaAvisos.clavePanel), findsNothing);
    });

    testWidgets('«Ver solicitudes» → lista filtrada por pendientes', (
      tester,
    ) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 900,
        avisos: RepositorioAvisosFalso(
          resumenAvisos([avisoPrueba(tipo: TipoAviso.solicitudNueva)]),
        ),
      );
      await abrir(tester);
      expect(find.byKey(CampanaAvisos.claveIrPagos), findsNothing);
      await tester.tap(find.byKey(CampanaAvisos.claveIrSolicitudes));
      await tester.pumpAndSettle();
      expect(rutaActual(c), Rutas.solicitudes);
      expect(
        c.read(filtroSolicitudesProvider).estado,
        EstadoCotizacion.pendiente,
      );
    });

    testWidgets('PAGO → «Pagos › Por revisar» con el pago abierto; al '
        'confirmarlo se refrescan los avisos', (tester) async {
      final avisos = RepositorioAvisosFalso(resumenAvisos([avisoPrueba()]));
      final pagos = RepositorioPagosFalso(bandeja: [bandejaPrueba()]);
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 1400,
        avisos: avisos,
        pagos: pagos,
      );
      // Un filtro distinto se reinicia a «Por revisar».
      c.read(filtroPagosProvider.notifier).filtrarPorEstado(null);

      await abrir(tester);
      await tester.tap(find.byKey(CampanaAvisos.claveAviso(0)));
      await tester.pumpAndSettle();
      expect(rutaActual(c), Rutas.pagoPorRevisar('g1'));
      expect(c.read(filtroPagosProvider).porRevisar, isTrue);
      expect(c.read(pagoPorAbrirProvider), isNull);
      expect(find.byKey(DialogoRevisarPago.claveConfirmar), findsOneWidget);

      final antes = avisos.llamadas;
      await tester.tap(find.byKey(DialogoRevisarPago.claveConfirmar));
      await tester.pumpAndSettle();
      expect(find.byKey(DialogoRevisarPago.claveConfirmar), findsNothing);
      expect(avisos.llamadas, greaterThan(antes));
    });

    testWidgets('PAGO ya revisado: solo la bandeja; «Ver pagos»', (
      tester,
    ) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 1400,
        avisos: RepositorioAvisosFalso(
          resumenAvisos([avisoPrueba(id: 'otro')]),
        ),
        pagos: RepositorioPagosFalso(bandeja: [bandejaPrueba()]),
      );
      await abrir(tester);
      await tester.tap(find.byKey(CampanaAvisos.claveAviso(0)));
      await tester.pumpAndSettle();
      expect(find.byKey(DialogoRevisarPago.claveConfirmar), findsNothing);
      expect(c.read(pagoPorAbrirProvider), isNull);

      await abrir(tester);
      await tester.tap(find.byKey(CampanaAvisos.claveIrPagos));
      await tester.pumpAndSettle();
      expect(rutaActual(c), Rutas.pagos);
    });

    testWidgets('PAGO con la bandeja en error: no se queda pendiente', (
      tester,
    ) async {
      final pagos = RepositorioPagosFalso()
        ..errorListar = const ApiException(
          tipo: TipoErrorApi.servidor,
          codigo: 'ERROR_INTERNO',
          mensaje: 'Error del servidor.',
          estadoHttp: 500,
        );
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 1400,
        avisos: RepositorioAvisosFalso(resumenAvisos([avisoPrueba()])),
        pagos: pagos,
      );
      await abrir(tester);
      await tester.tap(find.byKey(CampanaAvisos.claveAviso(0)));
      await tester.pumpAndSettle();
      expect(c.read(pagoPorAbrirProvider), isNull);
    });

    testWidgets('destino desconocido: cierra el panel sin navegar', (
      tester,
    ) async {
      final c = await montarFase4(
        tester,
        ruta: Rutas.inicio,
        alto: 900,
        avisos: RepositorioAvisosFalso(
          ResumenAvisos(
            total: 1,
            comprobantesPorRevisar: 0,
            solicitudesPendientes: 0,
            avisos: [
              Aviso(
                tipo: TipoAviso.otro,
                titulo: 'Otro aviso',
                mensaje: 'm',
                creadaEn: DateTime.utc(2026, 12, 22),
                destino: null,
              ),
            ],
          ),
        ),
      );
      await abrir(tester);
      await tester.tap(find.byKey(CampanaAvisos.claveAviso(0)));
      await tester.pumpAndSettle();
      expect(rutaActual(c), Rutas.inicio);
      expect(find.byKey(CampanaAvisos.clavePanel), findsNothing);
    });
  });
}
