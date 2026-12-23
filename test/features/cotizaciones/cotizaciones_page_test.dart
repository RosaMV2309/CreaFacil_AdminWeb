import 'package:creafacil_admin/app.dart';
import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/cotizaciones/domain/cotizacion.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/cotizacion_detalle_page.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/cotizaciones_page.dart';
import 'package:creafacil_admin/features/cotizaciones/presentation/widgets/dialogo_enviar_cotizacion.dart';
import 'package:creafacil_admin/features/estado_api/presentation/estado_api_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/avisos_falso.dart';
import '../../helpers/catalogo_falso.dart';
import '../../helpers/cotizaciones_falso.dart';
import '../../helpers/envolver.dart';
import '../../helpers/precios_falso.dart';
import '../../helpers/sesion_falsa.dart';

Future<ProviderContainer> _montar(
  WidgetTester tester,
  RepositorioCotizacionesFalso repo, {
  double ancho = 1280,
  double alto = 2400,
  String ruta = Rutas.cotizaciones,
}) async {
  fijarVentana(tester, ancho, alto);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        estadoApiRepositoryProvider.overrideWithValue(
          RepositorioEstadoApiFalso(() async => estadoConectado),
        ),
        ...sesionSimulada(almacen: AlmacenSesionMemoria(sesionPrueba())),
        ...avisosSimulados(),
        ...catalogoSimulado(),
        ...preciosSimulados(),
        ...cotizacionesSimuladas(repo),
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

Future<void> _pulsar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _campo(Key clave) =>
    find.descendant(of: find.byKey(clave), matching: find.byType(TextField));

Future<void> _escribir(WidgetTester tester, Key clave, String texto) async {
  await tester.enterText(_campo(clave), texto);
  await tester.pumpAndSettle();
}

Finder _en(Key clave, String texto) =>
    find.descendant(of: find.byKey(clave), matching: find.text(texto));

Finder _enAviso(String texto) => find.descendant(
  of: find.byKey(CotizacionDetallePage.claveAviso),
  matching: find.textContaining(texto),
);

RepositorioCotizacionesFalso _variadas() => RepositorioCotizacionesFalso([
  cotizacionPrueba(),
  cotizacionPrueba(
    id: 'c2',
    estado: EstadoCotizacion.enviada,
    cliente: 'Beto',
    precioFinal: '45.00',
  ),
  cotizacionPrueba(
    id: 'c3',
    estado: EstadoCotizacion.aceptada,
    cliente: 'Carla',
    precioFinal: '30.00',
  ),
  cotizacionPrueba(
    id: 'c4',
    estado: EstadoCotizacion.rechazada,
    cliente: 'Dani',
    servicio: 'Mural infantil',
  ),
]);

void main() {
  group('Lista', () {
    testWidgets('muestra las columnas y el estado de cada cotización', (
      tester,
    ) async {
      await _montar(tester, _variadas());

      expect(find.byType(CotizacionesPage), findsOneWidget);
      for (final t in [
        'Fecha',
        'Cliente',
        'Servicio',
        'Complejidad',
        'Cantidad',
        'Estimado',
        'Precio final',
        'Estado',
      ]) {
        expect(_en(CotizacionesPage.claveTabla, t), findsOneWidget, reason: t);
      }
      final fila = find.byKey(CotizacionesPage.claveFila('c1'));
      for (final t in [
        '08/12/2026 10:30',
        'Ana Cliente',
        'ana-c1@correo.test',
        'Piñata personalizada',
        'Media',
        '1',
        r'$ 38,63',
        '—',
        'Pendiente',
      ]) {
        expect(
          find.descendant(of: fila, matching: find.text(t)),
          findsOneWidget,
          reason: t,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(CotizacionesPage.claveFila('c2')),
          matching: find.text(r'$ 45,00'),
        ),
        findsOneWidget,
      );
      // Color de la paleta por estado.
      CfTagSeverity severidad(String estado) => tester
          .widget<CfTag>(
            find.ancestor(of: find.text(estado), matching: find.byType(CfTag)),
          )
          .severity;
      expect(severidad('Pendiente'), CfTagSeverity.warning);
      expect(severidad('Enviada'), CfTagSeverity.info);
      expect(severidad('Aceptada'), CfTagSeverity.success);
      expect(severidad('Rechazada'), CfTagSeverity.danger);
    });

    testWidgets('filtro por estado y vacío del filtro', (tester) async {
      final repo = _variadas();
      await _montar(tester, repo);
      expect(repo.llamadas.last, 'listar:1:todas');

      await _pulsar(tester, find.byKey(CotizacionesPage.claveFiltro));
      await _pulsar(tester, find.text('Aceptada').last);
      expect(repo.llamadas.last, 'listar:1:ACEPTADA');
      expect(find.byKey(CotizacionesPage.claveFila('c3')), findsOneWidget);
      expect(find.byKey(CotizacionesPage.claveFila('c1')), findsNothing);

      repo.cotizaciones.removeWhere(
        (c) => c.estado == EstadoCotizacion.rechazada,
      );
      await _pulsar(tester, find.byKey(CotizacionesPage.claveFiltro));
      await _pulsar(tester, find.text('Rechazada').last);
      expect(repo.llamadas.last, 'listar:1:RECHAZADA');
      expect(find.text('No hay cotizaciones rechazadas'), findsOneWidget);
      expect(find.text('Elige otro estado en el filtro.'), findsOneWidget);

      await _pulsar(tester, find.byKey(CotizacionesPage.claveFiltro));
      await _pulsar(tester, find.text('Todas').last);
      expect(repo.llamadas.last, 'listar:1:todas');
      expect(find.byKey(CotizacionesPage.claveFila('c1')), findsOneWidget);
    });

    testWidgets('lista vacía', (tester) async {
      await _montar(tester, RepositorioCotizacionesFalso());
      expect(find.text('Aún no hay cotizaciones'), findsOneWidget);
    });

    testWidgets('paginación de 20 en 20', (tester) async {
      final repo = RepositorioCotizacionesFalso([
        for (var i = 1; i <= 25; i++)
          cotizacionPrueba(id: 'p$i', cliente: 'Cliente $i'),
      ]);
      await _montar(tester, repo);

      expect(find.text('Página 1 de 2 · 25 registros'), findsOneWidget);
      expect(find.byKey(CotizacionesPage.claveFila('p21')), findsNothing);

      await _pulsar(tester, find.byKey(CfDataTable.claveSiguiente));
      expect(repo.llamadas.last, 'listar:2:todas');
      expect(find.text('Página 2 de 2 · 25 registros'), findsOneWidget);
      expect(find.byKey(CotizacionesPage.claveFila('p21')), findsOneWidget);
      expect(find.byKey(CotizacionesPage.claveFila('p1')), findsNothing);

      await _pulsar(tester, find.byKey(CfDataTable.claveAnterior));
      expect(repo.llamadas.last, 'listar:1:todas');
    });

    testWidgets('error al cargar, reintentar y actualizar', (tester) async {
      final repo = _variadas()
        ..errorListar = const ApiException(
          tipo: TipoErrorApi.sinConexion,
          codigo: 'SIN_CONEXION',
          mensaje: 'No hay conexión con el servidor.',
        );
      await _montar(tester, repo);

      expect(find.text('No se pudo cargar la información'), findsOneWidget);
      expect(find.text('No hay conexión con el servidor.'), findsOneWidget);

      repo.errorListar = null;
      await _pulsar(tester, find.text('Reintentar'));
      expect(find.byKey(CotizacionesPage.claveFila('c1')), findsOneWidget);

      final antes = repo.llamadas.length;
      await _pulsar(tester, find.byKey(CotizacionesPage.claveActualizar));
      expect(repo.llamadas.length, antes + 1);
    });
  });

  group('Detalle', () {
    testWidgets('desglose completo, nota RN-02 y volver', (tester) async {
      final contenedor = await _montar(tester, _variadas());

      await _pulsar(tester, find.byKey(CotizacionesPage.claveVer('c1')));
      expect(rutaActualDe(contenedor), '/cotizaciones/c1');
      expect(find.byType(CotizacionDetallePage), findsOneWidget);

      // Cliente y pedido.
      for (final t in [
        'Cotización · Piñata personalizada',
        'Ana Cliente',
        'ana-c1@correo.test',
        '1 unidad',
        '60,00 × 40,00 cm',
        'Piñata de unicornio con colores pastel',
        'Estimada',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      // Materiales: cantidad, precio unitario copiado y subtotal.
      for (final t in [
        'Silicona en barra',
        '6,00 unidad',
        r'$ 0,25',
        r'$ 1,50',
        'Cartulina',
        '4,00 pliego',
        r'$ 0,60',
        r'$ 2,40',
      ]) {
        expect(
          _en(CotizacionDetallePage.claveMateriales, t),
          findsOneWidget,
          reason: t,
        );
      }
      // Mano de obra, factor y total (valores del servidor).
      const resumen = CotizacionDetallePage.claveResumen;
      expect(_en(resumen, r'$ 5,90'), findsOneWidget);
      expect(_en(resumen, r'$ 25,00'), findsOneWidget);
      expect(
        _en(resumen, r'5,00 h por unidad × $ 5,00/h × 1 unidad'),
        findsOneWidget,
      );
      expect(_en(resumen, 'Factor de complejidad (Media)'), findsOneWidget);
      expect(_en(resumen, '×1,25'), findsOneWidget);
      expect(_en(resumen, 'Total estimado'), findsOneWidget);
      expect(_en(resumen, r'$ 38,63'), findsOneWidget);
      expect(_en(resumen, 'Precio final confirmado'), findsNothing);
      // Versión de precios y fechas.
      expect(find.text('Vigente desde 01/12/2026 09:00'), findsOneWidget);
      expect(find.text('08/12/2026 10:30'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(2));
      // Nota RN-02.
      expect(
        _en(
          CotizacionDetallePage.claveNotaPrecios,
          CotizacionDetallePage.textoNotaPrecios,
        ),
        findsOneWidget,
      );
      expect(find.byKey(CotizacionDetallePage.claveEnviar), findsOneWidget);

      await _pulsar(tester, find.byKey(CotizacionDetallePage.claveVolver));
      expect(rutaActualDe(contenedor), Rutas.cotizaciones);
    });

    for (final estado in [
      EstadoCotizacion.enviada,
      EstadoCotizacion.aceptada,
      EstadoCotizacion.rechazada,
    ]) {
      testWidgets('sin botón de enviar si está ${estado.etiqueta}', (
        tester,
      ) async {
        final repo = RepositorioCotizacionesFalso([
          cotizacionPrueba(
            estado: estado,
            precioFinal: '40.00',
            observaciones: 'Incluye entrega',
            anchoCm: null,
            altoCm: null,
          ),
        ]);
        await _montar(tester, repo, ruta: Rutas.cotizacion('c1'));

        expect(find.byKey(CotizacionDetallePage.claveEnviar), findsNothing);
        expect(
          _en(CotizacionDetallePage.claveEstado, estado.etiqueta),
          findsOneWidget,
        );
        expect(find.text('Precio confirmado'), findsOneWidget);
        expect(find.text('Precio final confirmado'), findsOneWidget);
        expect(find.text(r'$ 40,00'), findsOneWidget);
        expect(find.text('Incluye entrega'), findsOneWidget);
        expect(find.text('Sin medidas'), findsOneWidget);
        expect(find.text('08/12/2026 12:00'), findsOneWidget);
      });
    }

    testWidgets('404 al cargar el detalle y reintentar', (tester) async {
      final repo = RepositorioCotizacionesFalso();
      await _montar(tester, repo, ruta: Rutas.cotizacion('no-existe'));

      expect(find.text('No se pudo cargar la cotización'), findsOneWidget);
      expect(find.text('La cotización no existe.'), findsOneWidget);

      repo.cotizaciones.add(cotizacionPrueba(id: 'no-existe'));
      await _pulsar(tester, find.text('Reintentar'));
      expect(find.byKey(CotizacionDetallePage.claveEnviar), findsOneWidget);
    });
  });

  group('Enviar con precio final', () {
    Future<RepositorioCotizacionesFalso> abrir(
      WidgetTester tester, {
      double ancho = 1280,
    }) async {
      final repo = _variadas();
      await _montar(tester, repo, ancho: ancho, ruta: Rutas.cotizacion('c1'));
      await _pulsar(tester, find.byKey(CotizacionDetallePage.claveEnviar));
      return repo;
    }

    testWidgets('prellenado con el estimado, explicación y validaciones', (
      tester,
    ) async {
      final repo = await abrir(tester);

      expect(find.byType(DialogoEnviarCotizacion), findsOneWidget);
      expect(
        tester
            .widget<TextField>(_campo(DialogoEnviarCotizacion.clavePrecio))
            .controller!
            .text,
        '38.63',
      );
      expect(find.text(DialogoEnviarCotizacion.textoExplicacion), findsOne);
      expect(find.textContaining(r'Estimado del servidor: $ 38,63'), findsOne);

      for (final (valor, error) in [
        ('', 'Escribe el precio final.'),
        ('0', 'El precio final debe ser mayor que 0.'),
        ('1.234', 'El precio final admite como máximo 2 decimales.'),
        ('4,50', 'Usa el punto como separador decimal (por ejemplo, 4.50).'),
      ]) {
        await _escribir(tester, DialogoEnviarCotizacion.clavePrecio, valor);
        await _pulsar(tester, find.byKey(DialogoEnviarCotizacion.claveEnviar));
        expect(find.text(error), findsOneWidget, reason: valor);
      }
      expect(repo.llamadas.where((l) => l.startsWith('enviar')), isEmpty);

      await _pulsar(tester, find.byKey(DialogoEnviarCotizacion.claveCancelar));
      expect(find.byType(DialogoEnviarCotizacion), findsNothing);
      expect(find.byKey(CotizacionDetallePage.claveAviso), findsNothing);
    });

    testWidgets('éxito: mensaje y recarga del detalle y de la lista', (
      tester,
    ) async {
      final repo = await abrir(tester);
      await _escribir(tester, DialogoEnviarCotizacion.clavePrecio, '40');
      await _escribir(
        tester,
        DialogoEnviarCotizacion.claveObservaciones,
        '  Incluye entrega  ',
      );
      await _pulsar(tester, find.byKey(DialogoEnviarCotizacion.claveEnviar));

      expect(repo.enviados.single, {
        'precioFinal': '40.00',
        'observacionesAdmin': 'Incluye entrega',
      });
      expect(find.byType(DialogoEnviarCotizacion), findsNothing);
      expect(_enAviso('Cotización enviada'), findsOneWidget);
      expect(_enAviso(r'precio final $ 40,00'), findsOneWidget);
      // El detalle se volvió a pedir y ya no se puede enviar.
      expect(repo.llamadas.where((l) => l == 'obtener:c1'), hasLength(2));
      expect(_en(CotizacionDetallePage.claveEstado, 'Enviada'), findsOneWidget);
      expect(find.byKey(CotizacionDetallePage.claveEnviar), findsNothing);
      expect(find.text('Precio confirmado'), findsOneWidget);
      expect(find.text('Incluye entrega'), findsOneWidget);

      await _pulsar(tester, find.byKey(CotizacionDetallePage.claveVolver));
      final fila = find.byKey(CotizacionesPage.claveFila('c1'));
      expect(
        find.descendant(of: fila, matching: find.text('Enviada')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: fila, matching: find.text(r'$ 40,00')),
        findsOneWidget,
      );
    });

    testWidgets('409: mensaje claro y recarga', (tester) async {
      final repo = await abrir(tester)
        ..estadoAntesDeEnviar = EstadoCotizacion.enviada;
      await _pulsar(tester, find.byKey(DialogoEnviarCotizacion.claveEnviar));

      expect(find.byType(DialogoEnviarCotizacion), findsNothing);
      expect(_enAviso('No se pudo enviar'), findsOneWidget);
      expect(
        _enAviso(
          'Solo se puede enviar una cotización pendiente. Esta cotización '
          'está enviada. Se actualizaron los datos.',
        ),
        findsOneWidget,
      );
      expect(repo.llamadas.where((l) => l == 'obtener:c1'), hasLength(2));
      expect(find.byKey(CotizacionDetallePage.claveEnviar), findsNothing);
      expect(_en(CotizacionDetallePage.claveEstado, 'Enviada'), findsOneWidget);
    });

    testWidgets('400: cada error en su campo y el resto en un mensaje', (
      tester,
    ) async {
      final repo = await abrir(tester)
        ..errorEnviar = const ApiException(
          tipo: TipoErrorApi.validacion,
          codigo: 'VALIDACION',
          mensaje: 'Revisa los datos.',
          estadoHttp: 400,
          detalles: [
            DetalleErrorApi(
              campo: 'precioFinal',
              mensaje: 'El precio final debe ser mayor que 0',
            ),
            DetalleErrorApi(
              campo: 'observacionesAdmin',
              mensaje: 'Las observaciones no pueden superar 1000 caracteres',
            ),
            DetalleErrorApi(campo: 'body', mensaje: 'Campo no permitido'),
          ],
        );
      await _pulsar(tester, find.byKey(DialogoEnviarCotizacion.claveEnviar));

      expect(find.byType(DialogoEnviarCotizacion), findsOneWidget);
      expect(find.text('El precio final debe ser mayor que 0'), findsOneWidget);
      expect(
        find.text('Las observaciones no pueden superar 1000 caracteres'),
        findsOneWidget,
      );
      expect(
        _en(DialogoEnviarCotizacion.claveError, 'Campo no permitido'),
        findsOneWidget,
      );

      // Al corregir el campo, su error desaparece.
      await _escribir(tester, DialogoEnviarCotizacion.clavePrecio, '39');
      expect(find.text('El precio final debe ser mayor que 0'), findsNothing);
      expect(repo.enviados, hasLength(1));
    });

    testWidgets('error de red: CfMessage en el diálogo y se puede cerrar', (
      tester,
    ) async {
      final repo = await abrir(tester)
        ..errorEnviar = const ApiException(
          tipo: TipoErrorApi.sinConexion,
          codigo: 'SIN_CONEXION',
          mensaje: 'No hay conexión con el servidor.',
        );
      await _pulsar(tester, find.byKey(DialogoEnviarCotizacion.claveEnviar));

      expect(find.byType(DialogoEnviarCotizacion), findsOneWidget);
      expect(
        _en(
          DialogoEnviarCotizacion.claveError,
          'No hay conexión con el servidor.',
        ),
        findsOneWidget,
      );
      expect(repo.llamadas.where((l) => l == 'obtener:c1'), hasLength(1));

      await _pulsar(tester, find.byKey(CfDialog.claveCerrar));
      expect(find.byType(DialogoEnviarCotizacion), findsNothing);
    });
  });

  group('Diseño adaptable', () {
    testWidgets('móvil (375 px): tarjetas, detalle y diálogo sin desbordes', (
      tester,
    ) async {
      final contenedor = await _montar(tester, _variadas(), ancho: 375);

      expect(tester.takeException(), isNull);
      // En móvil la tabla se muestra como tarjetas con botón con texto.
      expect(_en(CotizacionesPage.claveTabla, 'Acciones'), findsNothing);
      final ver = find.byKey(CotizacionesPage.claveVer('c1'));
      expect(
        find.descendant(of: ver, matching: find.text('Ver detalle')),
        findsOneWidget,
      );

      await _pulsar(tester, ver);
      expect(rutaActualDe(contenedor), '/cotizaciones/c1');
      expect(tester.takeException(), isNull);
      expect(find.text('Silicona en barra'), findsOneWidget);

      await _pulsar(tester, find.byKey(CotizacionDetallePage.claveEnviar));
      expect(find.byType(DialogoEnviarCotizacion), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('escritorio (1280 px): tabla con encabezados y acciones', (
      tester,
    ) async {
      await _montar(tester, _variadas());
      expect(_en(CotizacionesPage.claveTabla, 'Acciones'), findsOneWidget);
      expect(find.byTooltip('Ver detalle'), findsNWidgets(4));

      await _pulsar(tester, find.byKey(CotizacionesPage.claveVer('c1')));
      expect(tester.takeException(), isNull);
      expect(find.text('Cliente'), findsOneWidget);
      expect(find.text('Pedido'), findsOneWidget);
    });
  });
}

String rutaActualDe(ProviderContainer c) =>
    c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;
