import 'package:creafacil_admin/app.dart';
import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/catalogo/domain/receta.dart';
import 'package:creafacil_admin/features/catalogo/domain/servicios.dart';
import 'package:creafacil_admin/features/catalogo/presentation/servicios_tab.dart';
import 'package:creafacil_admin/features/catalogo/presentation/widgets/receta_servicio.dart';
import 'package:creafacil_admin/features/estado_api/presentation/estado_api_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/avisos_falso.dart';
import '../../helpers/catalogo_falso.dart';
import '../../helpers/envolver.dart';
import '../../helpers/sesion_falsa.dart';

MaterialDeServicio _mat(
  String id,
  String nombre,
  String unidad, [
  String? cantidad,
  bool activo = true,
]) => MaterialDeServicio(
  id: id,
  nombre: nombre,
  unidad: unidad,
  activo: activo,
  cantidadReferencial: cantidad == null ? null : Precio.intentar(cantidad),
);

/// «Piñata de números»: receta completa y «Desde» de 10.00.
ServicioDetalle _pinata({String? precio = '10.00'}) => servicioPrueba(
  nombre: 'Piñata de números',
  precio: precio,
  horas: '1.10',
  materiales: [
    _mat('m1', 'Silicona', 'barra', '5'),
    _mat('m2', 'Papel crepé', 'pliego', '6'),
  ],
);

/// Servicio sin receta (no cotizable).
ServicioDetalle _sinReceta() => servicioPrueba(
  id: 's2',
  nombre: 'Mural grande',
  materiales: [_mat('m1', 'Silicona', 'barra')],
);

Future<void> _montar(
  WidgetTester tester, {
  required RepositorioServiciosFalso servicios,
  EstimadorFalso? estimador,
  double ancho = 1280,
  double alto = 1600,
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
        ...catalogoSimulado(
          categorias: RepositorioCategoriasFalso([categoriaPrueba()]),
          materiales: RepositorioMaterialesFalso([
            materialPrueba(nombre: 'Silicona', unidad: 'barra', precio: '0.25'),
            materialPrueba(id: 'm2', nombre: 'Papel crepé', precio: '0.40'),
          ]),
          servicios: servicios,
          estimador: estimador,
        ),
      ],
      child: const CreaFacilAdminApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(CreaFacilAdminApp)))
      .read(appRouterProvider)
      .go(Rutas.catalogo);
  await tester.pumpAndSettle();
  await _pulsar(tester, find.widgetWithText(Tab, 'Servicios'));
}

Future<void> _pulsar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _abrirReceta(WidgetTester tester, String id) =>
    _pulsar(tester, find.byKey(ServiciosTab.claveReceta(id)));

Future<void> _escribir(WidgetTester tester, Key clave, String texto) async {
  await tester.enterText(
    find.descendant(of: find.byKey(clave), matching: find.byType(TextField)),
    texto,
  );
  await tester.pumpAndSettle();
}

Finder _estimado(Complejidad c, String texto) => find.descendant(
  of: find.byKey(RecetaServicio.claveEstimado(c)),
  matching: find.text(texto),
);

String _etiqueta(WidgetTester tester) =>
    tester.widget<CfTag>(find.byKey(RecetaServicio.claveEtiqueta)).label;

void main() {
  testWidgets('al abrir un servicio con receta: horas, cantidades, '
      'estimados del servidor y «Cotizable» sin aviso', (tester) async {
    final estimador = EstimadorFalso();
    final repo = RepositorioServiciosFalso([_pinata()]);
    await _montar(tester, servicios: repo, estimador: estimador);

    await _abrirReceta(tester, 's1');

    expect(repo.llamadas, contains('obtener:s1'));
    expect(find.text('Receta del servicio'), findsOneWidget);
    expect(find.text('Piñata de números'), findsWidgets);
    expect(find.text('1.10'), findsOneWidget);
    expect(find.text('5.00'), findsOneWidget);
    expect(find.text('6.00'), findsOneWidget);
    // Unidad y precio unitario solo como referencia.
    expect(
      find.textContaining(r'Precio unitario: $ 0,25 (referencia)'),
      findsOneWidget,
    );
    expect(find.text('Cantidad (barra)'), findsOneWidget);
    // Tres llamadas, una por complejidad, sin repetirse.
    expect(estimador.llamadas, ['s1:BAJA', 's1:MEDIA', 's1:ALTA']);
    expect(_estimado(Complejidad.baja, r'$ 10,30'), findsOneWidget);
    expect(_estimado(Complejidad.media, r'$ 12,88'), findsOneWidget);
    expect(_estimado(Complejidad.alta, r'$ 15,45'), findsOneWidget);
    expect(find.text(r'$ 10,00'), findsOneWidget);
    expect(_etiqueta(tester), RecetaServicio.textoCotizable);
    expect(find.byKey(RecetaServicio.claveAvisoDesde), findsNothing);

    await tester.pumpAndSettle();
    expect(estimador.llamadas, hasLength(3));

    // «Volver a calcular» repite las 3 llamadas solo al pulsarlo.
    await _pulsar(tester, find.byKey(RecetaServicio.claveRecalcular));
    expect(estimador.llamadas, hasLength(6));
  });

  testWidgets('guardar envía solo horas y cantidades con los mismos '
      'materiales y después muestra el estimado', (tester) async {
    final estimador = EstimadorFalso();
    final repo = RepositorioServiciosFalso([_pinata()]);
    await _montar(tester, servicios: repo, estimador: estimador);
    await _abrirReceta(tester, 's1');
    estimador.llamadas.clear();

    await _escribir(tester, RecetaServicio.claveHoras, '2');
    await _escribir(tester, RecetaServicio.claveCantidad('m2'), '');
    await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));

    expect(repo.ultimosCambios, {
      'horasManoObraReferencia': '2.00',
      'materiales': [
        {'materialId': 'm1', 'cantidadReferencial': '5.00'},
        {'materialId': 'm2', 'cantidadReferencial': null},
      ],
    });
    expect(find.text(RecetaServicio.textoGuardada), findsOneWidget);
    expect(estimador.llamadas, ['s1:BAJA', 's1:MEDIA', 's1:ALTA']);
    expect(_etiqueta(tester), RecetaServicio.textoCotizable);

    // Sin cambios: no se envía nada.
    final antes = repo.llamadas.length;
    await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));
    expect(find.text(RecetaServicio.textoSinCambios), findsOneWidget);
    expect(repo.llamadas, hasLength(antes));

    // «Cerrar» devuelve el servicio guardado y se cierra el diálogo.
    await _pulsar(tester, find.widgetWithText(CfButton, 'Cerrar'));
    expect(find.byType(RecetaServicio), findsNothing);
  });

  testWidgets('vaciar la receta: no cotizable → «Se cotiza por WhatsApp» '
      'sin llamar al cálculo', (tester) async {
    final estimador = EstimadorFalso();
    final repo = RepositorioServiciosFalso([_pinata()]);
    await _montar(tester, servicios: repo, estimador: estimador);
    await _abrirReceta(tester, 's1');
    estimador.llamadas.clear();

    await _escribir(tester, RecetaServicio.claveHoras, '');
    await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));

    expect(repo.ultimosCambios!['horasManoObraReferencia'], isNull);
    expect(estimador.llamadas, isEmpty);
    expect(_etiqueta(tester), RecetaServicio.textoWhatsapp);
  });

  testWidgets('servicio sin receta al abrir: no llama y muestra WhatsApp', (
    tester,
  ) async {
    final estimador = EstimadorFalso();
    await _montar(
      tester,
      servicios: RepositorioServiciosFalso([_sinReceta()]),
      estimador: estimador,
    );
    await _abrirReceta(tester, 's2');

    expect(estimador.llamadas, isEmpty);
    expect(_etiqueta(tester), RecetaServicio.textoWhatsapp);
    expect(find.byKey(RecetaServicio.claveRecalcular), findsNothing);
  });

  testWidgets('422 del servidor → «Se cotiza por WhatsApp»', (tester) async {
    final estimador = EstimadorFalso(
      error: errorCatalogo(
        422,
        'NO_COTIZABLE',
        'Este servicio se cotiza por WhatsApp.',
      ),
    );
    await _montar(
      tester,
      servicios: RepositorioServiciosFalso([_pinata()]),
      estimador: estimador,
    );
    await _abrirReceta(tester, 's1');

    expect(estimador.llamadas, hasLength(1));
    expect(_etiqueta(tester), RecetaServicio.textoWhatsapp);
    expect(
      find.textContaining('Este servicio se cotiza por WhatsApp.'),
      findsOneWidget,
    );
  });

  testWidgets('429: mensaje claro, se detiene y se puede volver a calcular', (
    tester,
  ) async {
    final estimador = EstimadorFalso(
      error: errorCatalogo(429, 'DEMASIADOS_INTENTOS', 'Demasiadas.'),
      fallaEn: 1,
    );
    await _montar(
      tester,
      servicios: RepositorioServiciosFalso([_pinata()]),
      estimador: estimador,
    );
    await _abrirReceta(tester, 's1');

    expect(estimador.llamadas, hasLength(2));
    expect(find.text(RecetaServicio.textoLimite), findsOneWidget);
    expect(find.byKey(RecetaServicio.claveEtiqueta), findsNothing);
    await tester.pumpAndSettle();
    expect(estimador.llamadas, hasLength(2));

    estimador.error = null;
    await _pulsar(tester, find.byKey(RecetaServicio.claveRecalcular));
    expect(_etiqueta(tester), RecetaServicio.textoCotizable);
  });

  testWidgets('otro error del cálculo: CfMessage de error', (tester) async {
    await _montar(
      tester,
      servicios: RepositorioServiciosFalso([_pinata()]),
      estimador: EstimadorFalso(
        error: errorCatalogo(500, 'ERROR_INTERNO', 'Servidor caído.'),
      ),
    );
    await _abrirReceta(tester, 's1');
    expect(find.text('No se pudo calcular el estimado'), findsOneWidget);
    expect(find.text('Servidor caído.'), findsOneWidget);
  });

  for (final (caso, baja, aviso) in [
    ('por arriba', '12.51', true),
    ('por abajo', '7.49', true),
    ('dentro del margen', '12.50', false),
  ]) {
    testWidgets('aviso del 25 % $caso (no bloquea el guardado)', (
      tester,
    ) async {
      final repo = RepositorioServiciosFalso([_pinata()]);
      await _montar(
        tester,
        servicios: repo,
        estimador: EstimadorFalso(
          valores: {
            Complejidad.baja: baja,
            Complejidad.media: '13.00',
            Complejidad.alta: '16.00',
          },
        ),
      );
      await _abrirReceta(tester, 's1');

      expect(
        find.text(RecetaServicio.textoAvisoDesde),
        aviso ? findsOneWidget : findsNothing,
      );
      if (aviso) {
        expect(
          tester
              .widget<CfMessage>(find.byKey(RecetaServicio.claveAvisoDesde))
              .severity,
          CfMessageSeverity.warning,
        );
        // Se puede guardar igualmente.
        await _escribir(tester, RecetaServicio.claveHoras, '1.2');
        await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));
        expect(repo.ultimosCambios, isNotNull);
      }
    });
  }

  testWidgets('sin «Desde» no hay aviso', (tester) async {
    await _montar(
      tester,
      servicios: RepositorioServiciosFalso([_pinata(precio: null)]),
      estimador: EstimadorFalso(
        valores: {
          Complejidad.baja: '99.00',
          Complejidad.media: '99.00',
          Complejidad.alta: '99.00',
        },
      ),
    );
    await _abrirReceta(tester, 's1');
    expect(find.text('Sin precio'), findsOneWidget);
    expect(find.text(RecetaServicio.textoAvisoDesde), findsNothing);
  });

  testWidgets('validación en el cliente y errores 400 del servidor', (
    tester,
  ) async {
    final repo = RepositorioServiciosFalso([_pinata()]);
    await _montar(tester, servicios: repo, estimador: EstimadorFalso());
    await _abrirReceta(tester, 's1');

    await _escribir(tester, RecetaServicio.claveHoras, '1,5');
    await _escribir(tester, RecetaServicio.claveCantidad('m1'), '0');
    await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));
    expect(find.textContaining('punto como separador'), findsOneWidget);
    expect(find.textContaining('mayor que 0'), findsOneWidget);
    expect(repo.ultimosCambios, isNull);

    repo.errorGuardar = errorCatalogo(400, 'VALIDACION', 'Datos no válidos', [
      {
        'campo': 'materiales.1.cantidadReferencial',
        'ubicacion': 'body',
        'mensaje': 'Cantidad del servidor',
      },
      {
        'campo': 'horasManoObraReferencia',
        'ubicacion': 'body',
        'mensaje': 'Horas del servidor',
      },
    ]);
    await _escribir(tester, RecetaServicio.claveHoras, '1.5');
    await _escribir(tester, RecetaServicio.claveCantidad('m1'), '4');
    await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));
    expect(find.text('Cantidad del servidor'), findsOneWidget);
    expect(find.text('Horas del servidor'), findsOneWidget);
    expect(find.byKey(RecetaServicio.claveAviso), findsNothing);

    // Al escribir se limpia el error del campo.
    await _escribir(tester, RecetaServicio.claveHoras, '1.6');
    expect(find.text('Horas del servidor'), findsNothing);

    // Otro error (409/500…): CfMessage.
    repo.errorGuardar = errorCatalogo(404, 'NO_ENCONTRADO', 'No existe.');
    await _pulsar(tester, find.byKey(RecetaServicio.claveGuardar));
    expect(find.text('No existe.'), findsOneWidget);
  });

  testWidgets('error al abrir la receta: aviso en la tabla', (tester) async {
    final repo = RepositorioServiciosFalso([_pinata()])
      ..errorObtener = errorCatalogo(404, 'NO_ENCONTRADO', 'Ya no existe.');
    await _montar(tester, servicios: repo, estimador: EstimadorFalso());
    await _abrirReceta(tester, 's1');
    expect(find.byType(RecetaServicio), findsNothing);
    expect(find.text('Ya no existe.'), findsOneWidget);
  });

  testWidgets('sin materiales e inactivos: avisos', (tester) async {
    await _montar(
      tester,
      servicios: RepositorioServiciosFalso([
        servicioPrueba(id: 's3', nombre: 'Vacío'),
        servicioPrueba(
          id: 's4',
          nombre: 'Con inactivo',
          materiales: [_mat('m9', 'Barniz', 'litro', '1', false)],
        ),
      ]),
      estimador: EstimadorFalso(),
    );
    await _abrirReceta(tester, 's3');
    expect(find.textContaining('no tiene materiales habituales'), findsOne);
    await _pulsar(tester, find.widgetWithText(CfButton, 'Cerrar'));

    await _abrirReceta(tester, 's4');
    expect(find.text('Inactivo: no cuenta en el estimado'), findsOneWidget);
  });

  for (final (nombre, ancho) in [('móvil', 375.0), ('escritorio', 1280.0)]) {
    testWidgets('diseño adaptable de la receta: $nombre', (tester) async {
      await _montar(
        tester,
        servicios: RepositorioServiciosFalso([_pinata()]),
        estimador: EstimadorFalso(),
        ancho: ancho,
        alto: 1800,
      );
      await _abrirReceta(tester, 's1');
      expect(tester.takeException(), isNull);
      final campo = tester.getTopLeft(
        find.byKey(RecetaServicio.claveCantidad('m1')),
      );
      final nombreMat = tester.getTopLeft(find.text('Silicona'));
      // En móvil la cantidad va debajo del nombre; en escritorio, al lado.
      expect(campo.dy > nombreMat.dy + 20, ancho < 600);
    });
  }
}
