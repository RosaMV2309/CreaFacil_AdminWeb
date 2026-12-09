import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/data/catalogo_modelos.dart';
import 'package:creafacil_admin/features/catalogo/data/catalogo_repositories_impl.dart';
import 'package:creafacil_admin/features/catalogo/data/estimador_repository_impl.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/catalogo/domain/receta.dart';
import 'package:creafacil_admin/features/catalogo/domain/servicios.dart';
import 'package:creafacil_admin/features/catalogo/presentation/widgets/receta_servicio.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/catalogo_falso.dart';

Precio _p(String t) => Precio.intentar(t)!;

MaterialDeServicio _mat(String id, [String? cantidad]) => MaterialDeServicio(
  id: id,
  nombre: 'Material $id',
  unidad: 'unidad',
  activo: true,
  cantidadReferencial: cantidad == null ? null : _p(cantidad),
);

EstimadorRepositoryImpl _estimador(AdaptadorHttpFalso a) =>
    EstimadorRepositoryImpl(
      ApiClient(
        baseUrl: 'http://api.test/api/v1',
        proveedorToken: const ProveedorTokenSinSesion(),
        dio: Dio()..httpClientAdapter = a,
      ),
    );

void main() {
  group('estimadoAlejadoDelDesde (aviso informativo del 25 %)', () {
    test('por arriba: más de un 25 % → aviso', () {
      expect(
        estimadoAlejadoDelDesde(estimadoBaja: _p('12.51'), desde: _p('10')),
        isTrue,
      );
    });

    test('por abajo: más de un 25 % → aviso', () {
      expect(
        estimadoAlejadoDelDesde(estimadoBaja: _p('7.49'), desde: _p('10')),
        isTrue,
      );
    });

    test('dentro del margen (incluido el 25 % exacto) → sin aviso', () {
      for (final e in ['10.30', '12.50', '7.50', '10.00']) {
        expect(
          estimadoAlejadoDelDesde(estimadoBaja: _p(e), desde: _p('10')),
          isFalse,
          reason: e,
        );
      }
    });

    test('sin «Desde» (o «Desde» 0) → sin aviso', () {
      expect(
        estimadoAlejadoDelDesde(estimadoBaja: _p('99'), desde: null),
        isFalse,
      );
      expect(
        estimadoAlejadoDelDesde(
          estimadoBaja: _p('99'),
          desde: const Precio.centavos(0),
        ),
        isFalse,
      );
    });
  });

  group('DatosReceta', () {
    final servicio = servicioPrueba(
      horas: '1.10',
      materiales: [_mat('m1', '5'), _mat('m2')],
    );

    test('aJson: solo horas y cantidades, mismos materiales y orden', () {
      final datos = DatosReceta(
        horas: _p('2'),
        cantidades: {'m1': _p('3.5'), 'm2': null, 'ajeno': _p('9')},
      );
      expect(datos.aJson(servicio), {
        'horasManoObraReferencia': '2.00',
        'materiales': [
          {'materialId': 'm1', 'cantidadReferencial': '3.50'},
          {'materialId': 'm2', 'cantidadReferencial': null},
        ],
      });
      expect(const DatosReceta(horas: null, cantidades: {}).aJson(servicio), {
        'horasManoObraReferencia': null,
        'materiales': [
          {'materialId': 'm1', 'cantidadReferencial': null},
          {'materialId': 'm2', 'cantidadReferencial': null},
        ],
      });
    });

    test('igualA detecta si no hay cambios', () {
      expect(
        DatosReceta(
          horas: _p('1.1'),
          cantidades: {'m1': _p('5.00'), 'm2': null},
        ).igualA(servicio),
        isTrue,
      );
      expect(
        DatosReceta(
          horas: _p('1.1'),
          cantidades: {'m1': _p('5'), 'm2': _p('1')},
        ).igualA(servicio),
        isFalse,
      );
      expect(
        DatosReceta(horas: null, cantidades: {'m1': _p('5')}).igualA(servicio),
        isFalse,
      );
    });
  });

  group('ValidacionesReceta', () {
    test('horas y cantidades opcionales con los límites del servidor', () {
      expect(ValidacionesReceta.horas(''), isNull);
      expect(ValidacionesReceta.horas(null), isNull);
      expect(ValidacionesReceta.horas('1.1'), isNull);
      expect(ValidacionesReceta.horas('1,1'), contains('punto'));
      expect(ValidacionesReceta.horas('x'), contains('número válido'));
      expect(ValidacionesReceta.horas('1.111'), contains('2 decimales'));
      expect(ValidacionesReceta.horas('0'), contains('mayor que 0'));
      expect(ValidacionesReceta.horas('1000'), contains('999.99'));
      expect(ValidacionesReceta.cantidad('99999.99'), isNull);
      expect(ValidacionesReceta.cantidad('100000'), contains('99999.99'));
      expect(ValidacionesReceta.leer('  '), isNull);
      expect(ValidacionesReceta.leer('2.5'), _p('2.50'));
    });
  });

  group('pedirEstimados', () {
    test('3 llamadas (baja, media, alta) con cantidad 1', () async {
      final e = EstimadorFalso();
      final r = await pedirEstimados(e, 's1');
      expect(e.llamadas, ['s1:BAJA', 's1:MEDIA', 's1:ALTA']);
      expect((r as EstimadosListos).valores[Complejidad.baja], _p('10.30'));
    });

    test('422 → WhatsApp y no sigue llamando', () async {
      final e = EstimadorFalso(
        error: errorCatalogo(
          422,
          'NO_COTIZABLE',
          'Este servicio se cotiza por WhatsApp.',
        ),
      );
      final r = await pedirEstimados(e, 's1');
      expect(r, isA<EstimadosWhatsapp>());
      expect(e.llamadas, hasLength(1));
    });

    test('429 a mitad → límite y se detiene', () async {
      final e = EstimadorFalso(
        error: errorCatalogo(429, 'DEMASIADOS_INTENTOS', 'Espera.'),
        fallaEn: 1,
      );
      expect(await pedirEstimados(e, 's1'), isA<EstimadosLimite>());
      expect(e.llamadas, hasLength(2));
    });

    test('otro error → mensaje del servidor', () async {
      final e = EstimadorFalso(
        error: errorCatalogo(404, 'NO_ENCONTRADO', 'No disponible.'),
      );
      final r = await pedirEstimados(e, 's1');
      expect((r as EstimadosError).mensaje, 'No disponible.');
    });
  });

  group('EstimadorRepositoryImpl', () {
    test('POST /cotizaciones/calcular → valorEstimado', () async {
      final a = AdaptadorHttpFalso(
        (_) async =>
            respuestaJson(200, {'valorEstimado': '10.30', 'esEstimada': true}),
      );
      final v = await _estimador(a).calcular('s1', Complejidad.media);
      expect(a.peticiones.single.path, '/cotizaciones/calcular');
      expect(a.peticiones.single.data, {
        'servicioId': 's1',
        'complejidad': 'MEDIA',
        'cantidad': 1,
      });
      expect(v, _p('10.30'));
    });

    test('422 y 429 llegan como ApiException; forma rara → inválida', () async {
      for (final estado in [422, 429]) {
        final a = AdaptadorHttpFalso(
          (_) async => respuestaJson(estado, {
            'error': {'codigo': 'X', 'mensaje': 'm'},
          }),
        );
        await expectLater(
          _estimador(a).calcular('s1', Complejidad.baja),
          throwsA(
            isA<ApiException>().having((e) => e.estadoHttp, 'http', estado),
          ),
        );
      }
      for (final cuerpo in [
        <Object>[],
        {'valorEstimado': 10.3},
      ]) {
        final a = AdaptadorHttpFalso((_) async => respuestaJson(200, cuerpo));
        await expectLater(
          _estimador(a).calcular('s1', Complejidad.baja),
          throwsA(same(respuestaInvalidaCatalogo)),
        );
      }
    });
  });

  test('modelo: horas, cantidades y cotizable de la ficha admin', () {
    final json = jsonServicio(detalle: true)
      ..['cotizable'] = true
      ..['horasManoObraReferencia'] = '1.10'
      ..['materiales'] = [
        {
          'id': 'm1',
          'nombre': 'Silicona',
          'unidad': 'barra',
          'activo': true,
          'cantidadReferencial': '5.00',
        },
        {
          'id': 'm2',
          'nombre': 'Fomix',
          'unidad': 'pliego',
          'activo': true,
          'cantidadReferencial': null,
        },
      ];
    final s = CatalogoModelos.servicioDetalle(json);
    expect(s.cotizable, isTrue);
    expect(s.horasManoObraReferencia, _p('1.10'));
    expect(s.materiales.first.cantidadReferencial, _p('5'));
    expect(s.materiales.last.cantidadReferencial, isNull);
    // Sin el campo (versiones anteriores de la API): no cotizable.
    expect(CatalogoModelos.servicioResumen(jsonServicio()).cotizable, isFalse);
  });
}
