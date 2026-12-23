import 'package:creafacil_admin/app.dart';
import 'package:creafacil_admin/core/design_system/cf_components.dart';
import 'package:creafacil_admin/core/router/app_router.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/estado_api/presentation/estado_api_providers.dart';
import 'package:creafacil_admin/features/precios/domain/configuracion_precios.dart';
import 'package:creafacil_admin/features/precios/presentation/precios_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/avisos_falso.dart';
import '../../helpers/catalogo_falso.dart';
import '../../helpers/envolver.dart';
import '../../helpers/precios_falso.dart';
import '../../helpers/sesion_falsa.dart';

Future<void> _montar(
  WidgetTester tester,
  RepositorioPreciosFalso repo, {
  double ancho = 1280,
  double alto = 2000,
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
        ...preciosSimulados(repo),
      ],
      child: const CreaFacilAdminApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(CreaFacilAdminApp)))
      .read(appRouterProvider)
      .go(Rutas.precios);
  await tester.pumpAndSettle();
}

Future<void> _pulsar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _escribir(WidgetTester tester, Key clave, String texto) async {
  await tester.enterText(
    find.descendant(of: find.byKey(clave), matching: find.byType(TextField)),
    texto,
  );
  await tester.pumpAndSettle();
}

Finder _enAviso(String texto) => find.descendant(
  of: find.byKey(PreciosPage.claveAviso),
  matching: find.textContaining(texto),
);

Finder _enTabla(String texto) => find.descendant(
  of: find.byKey(PreciosPage.claveHistorial),
  matching: find.text(texto),
);

void main() {
  testWidgets('carga la vigente, «vigente desde» y el historial', (
    tester,
  ) async {
    await _montar(tester, RepositorioPreciosFalso(configuracionPrueba()));

    expect(find.byType(PreciosPage), findsOneWidget);
    final vigente = find.byKey(PreciosPage.claveVigente);
    expect(
      find.descendant(of: vigente, matching: find.text(r'$ 5,00')),
      findsOneWidget,
    );
    for (final f in ['×1,00', '×1,25', '×1,50']) {
      expect(find.descendant(of: vigente, matching: find.text(f)), findsOne);
    }
    expect(
      find.descendant(
        of: vigente,
        matching: find.textContaining('Vigente desde 08/12/2026 10:30'),
      ),
      findsOneWidget,
    );
    // Historial: vigente + 1 anterior, con desde y hasta.
    expect(_enTabla(r'$ 4,00'), findsOneWidget);
    expect(_enTabla('01/12/2026 09:00'), findsOneWidget);
    expect(_enTabla('08/12/2026 10:30'), findsNWidgets(2));
    // El formulario empieza con los valores vigentes.
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(PreciosPage.claveMedia),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      '1.25',
    );
  });

  testWidgets('mismos valores → 200 creada:false «No hay cambios»', (
    tester,
  ) async {
    final repo = RepositorioPreciosFalso(configuracionPrueba());
    await _montar(tester, repo);

    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    expect(find.text(PreciosPage.textoConfirmacion), findsOneWidget);
    await _pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));

    expect(repo.llamadas, ['obtener', 'guardar']);
    expect(_enAviso(PreciosPage.textoSinCambios), findsOneWidget);
    expect(
      tester.widget<CfMessage>(find.byKey(PreciosPage.claveAviso)).severity,
      CfMessageSeverity.info,
    );
    expect(repo.configuracion!.historial, hasLength(1));
  });

  testWidgets('valores nuevos → 201: éxito y la tabla se actualiza', (
    tester,
  ) async {
    final repo = RepositorioPreciosFalso(configuracionPrueba());
    await _montar(tester, repo);

    await _escribir(tester, PreciosPage.claveTarifa, '6.5');
    await _escribir(tester, PreciosPage.claveAlta, '1.75');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    await _pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));

    expect(repo.enviados.single, {
      'costoManoObraHora': '6.50',
      'factores': {'BAJA': '1.00', 'MEDIA': '1.25', 'ALTA': '1.75'},
    });
    expect(_enAviso(PreciosPage.textoCreada), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(PreciosPage.claveVigente),
        matching: find.text(r'$ 6,50'),
      ),
      findsOneWidget,
    );
    expect(_enTabla(r'$ 6,50'), findsOneWidget);
    expect(_enTabla(r'$ 5,00'), findsOneWidget);
    expect(_enTabla(r'$ 4,00'), findsOneWidget);

    // Cerrar el aviso.
    await _pulsar(
      tester,
      find.descendant(
        of: find.byKey(PreciosPage.claveAviso),
        matching: find.byType(IconButton),
      ),
    );
    expect(find.byKey(PreciosPage.claveAviso), findsNothing);
  });

  testWidgets('cancelar la confirmación no envía nada', (tester) async {
    final repo = RepositorioPreciosFalso(configuracionPrueba());
    await _montar(tester, repo);

    await _escribir(tester, PreciosPage.claveTarifa, '7');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    await _pulsar(tester, find.byKey(CfConfirmDialog.claveCancelar));

    expect(repo.llamadas, ['obtener']);
  });

  testWidgets('validaciones en el cliente sin llamar a la API', (tester) async {
    final repo = RepositorioPreciosFalso(configuracionPrueba());
    await _montar(tester, repo);

    await _escribir(tester, PreciosPage.claveTarifa, '0');
    await _escribir(tester, PreciosPage.claveBaja, '1,1');
    await _escribir(tester, PreciosPage.claveMedia, '');
    await _escribir(tester, PreciosPage.claveAlta, '6');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));

    expect(find.text('El costo por hora debe ser mayor que 0.'), findsOne);
    expect(find.textContaining('punto como separador'), findsOneWidget);
    expect(find.text('Escribe el factor.'), findsOneWidget);
    expect(find.text('El factor debe estar entre 0.50 y 5.00.'), findsOne);
    expect(find.byType(CfConfirmDialog), findsNothing);

    // Orden de los factores: alta menor que media.
    await _escribir(tester, PreciosPage.claveTarifa, '5');
    await _escribir(tester, PreciosPage.claveBaja, '1');
    await _escribir(tester, PreciosPage.claveMedia, '1.25');
    await _escribir(tester, PreciosPage.claveAlta, '1.20');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    expect(find.text(ValidacionesPrecios.mensajeOrdenAlta), findsOneWidget);
    expect(find.byType(CfConfirmDialog), findsNothing);

    // Al escribir de nuevo, el error desaparece.
    await _escribir(tester, PreciosPage.claveAlta, '1.50');
    expect(find.text(ValidacionesPrecios.mensajeOrdenAlta), findsNothing);
    expect(repo.llamadas, ['obtener']);
  });

  testWidgets('400 del servidor: error en su campo y en CfMessage', (
    tester,
  ) async {
    final repo = RepositorioPreciosFalso(configuracionPrueba())
      ..errorGuardar = errorCatalogo(400, 'VALIDACION', 'Datos no válidos', [
        {
          'campo': 'factores.MEDIA',
          'ubicacion': 'body',
          'mensaje': 'El factor MEDIA no puede ser menor que el factor BAJA',
        },
        {'campo': 'otro', 'ubicacion': 'body', 'mensaje': 'Campo extraño'},
      ]);
    await _montar(tester, repo);

    await _escribir(tester, PreciosPage.claveTarifa, '6');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    await _pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));

    expect(
      find.text('El factor MEDIA no puede ser menor que el factor BAJA'),
      findsOneWidget,
    );
    expect(_enAviso('Campo extraño'), findsOneWidget);

    // 403 u otros errores: solo CfMessage.
    repo.errorGuardar = errorCatalogo(403, 'PROHIBIDO', 'Sin permiso.');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    await _pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));
    expect(_enAviso('Sin permiso.'), findsOneWidget);
  });

  testWidgets('sin vigente (404): aviso y formulario vacío', (tester) async {
    final repo = RepositorioPreciosFalso();
    await _montar(tester, repo);

    expect(find.byKey(PreciosPage.claveSinVigente), findsOneWidget);
    expect(find.text('Aún no hay versiones'), findsOneWidget);

    await _escribir(tester, PreciosPage.claveTarifa, '5');
    await _escribir(tester, PreciosPage.claveBaja, '1');
    await _escribir(tester, PreciosPage.claveMedia, '1.25');
    await _escribir(tester, PreciosPage.claveAlta, '1.5');
    await _pulsar(tester, find.byKey(PreciosPage.claveGuardar));
    await _pulsar(tester, find.byKey(CfConfirmDialog.claveConfirmar));

    expect(_enAviso(PreciosPage.textoCreada), findsOneWidget);
    expect(find.byKey(PreciosPage.claveVigente), findsOneWidget);
  });

  testWidgets('error al cargar y «Reintentar»', (tester) async {
    final repo = RepositorioPreciosFalso(configuracionPrueba())
      ..errorObtener = errorCatalogo(500, 'ERROR_INTERNO', 'Servidor caído.');
    await _montar(tester, repo);

    expect(find.text('Servidor caído.'), findsOneWidget);
    repo.errorObtener = null;
    await _pulsar(tester, find.text('Reintentar'));
    expect(find.byKey(PreciosPage.claveVigente), findsOneWidget);
  });

  for (final (nombre, ancho) in [('móvil', 375.0), ('escritorio', 1280.0)]) {
    testWidgets('diseño adaptable: $nombre sin desbordes', (tester) async {
      await _montar(
        tester,
        RepositorioPreciosFalso(configuracionPrueba()),
        ancho: ancho,
        alto: 2400,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(PreciosPage.claveGuardar), findsOneWidget);
      final y1 = tester.getTopLeft(find.byKey(PreciosPage.claveTarifa)).dy;
      final y2 = tester.getTopLeft(find.byKey(PreciosPage.claveBaja)).dy;
      // En móvil los campos van uno debajo de otro; en escritorio, de 2 en 2.
      expect(y1 == y2, ancho >= 1024);
    });
  }

  test('formatos de la página', () {
    expect(PreciosPage.decimal(const Precio.centavos(125)), '1,25');
    expect(PreciosPage.factor(const Precio.centavos(150)), '×1,50');
  });
}
