import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/data/catalogo_repositories_impl.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/precios/data/configuracion_precios_repository_impl.dart';
import 'package:creafacil_admin/features/precios/domain/configuracion_precios.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/precios_falso.dart';

AdaptadorHttpFalso _adaptador(int estado, Object cuerpo) =>
    AdaptadorHttpFalso((_) async => respuestaJson(estado, cuerpo));

ConfiguracionPreciosRepositoryImpl _repo(AdaptadorHttpFalso a) =>
    ConfiguracionPreciosRepositoryImpl(
      ApiClient(
        baseUrl: 'http://api.test/api/v1',
        proveedorToken: const ProveedorTokenSinSesion(),
        dio: Dio()..httpClientAdapter = a,
      ),
    );

Map<String, Object?> _version({
  String id = 'v2',
  String tarifa = '5.00',
  String? hasta,
  Object? creadaPor = const {'nombre': 'Rosa'},
}) => {
  'id': id,
  'costoManoObraHora': tarifa,
  'factores': {'BAJA': '1.00', 'MEDIA': '1.25', 'ALTA': '1.50'},
  'vigenteDesde': '2026-12-08T15:30:00.000Z',
  'vigenteHasta': ?hasta,
  'creadaPor': creadaPor,
};

Map<String, Object?> _cuerpo({bool? creada}) => {
  'creada': ?creada,
  'vigente': _version(),
  'historial': [
    _version(
      id: 'v1',
      tarifa: '4.00',
      hasta: '2026-12-08T15:30:00.000Z',
      creadaPor: null,
    ),
  ],
};

const _datos = DatosPrecios(
  costoManoObraHora: Precio.centavos(500),
  factorBaja: Precio.centavos(100),
  factorMedia: Precio.centavos(125),
  factorAlta: Precio.centavos(150),
);

void main() {
  group('ConfiguracionPreciosRepositoryImpl', () {
    test('GET → vigente e historial', () async {
      final a = _adaptador(200, _cuerpo());
      final c = (await _repo(a).obtener())!;

      expect(a.peticiones.single.path, '/admin/configuracion-precios');
      expect(c.vigente.costoManoObraHora.textoApi, '5.00');
      expect(c.vigente.factorMedia.textoApi, '1.25');
      expect(c.vigente.esVigente, isTrue);
      expect(c.vigente.creadaPor, 'Rosa');
      expect(c.historial.single.vigenteHasta, isNotNull);
      expect(c.historial.single.creadaPor, isNull);
      expect(c.versiones.map((v) => v.id), ['v2', 'v1']);
    });

    test('GET 404 sin vigente → null; otros errores se propagan', () async {
      final sin = _adaptador(404, {
        'error': {'codigo': 'NO_ENCONTRADO', 'mensaje': 'No hay vigente.'},
      });
      expect(await _repo(sin).obtener(), isNull);

      final caida = _adaptador(500, {
        'error': {'codigo': 'ERROR_INTERNO', 'mensaje': 'Falló.'},
      });
      await expectLater(
        _repo(caida).obtener(),
        throwsA(isA<ApiException>().having((e) => e.estadoHttp, 'http', 500)),
      );
    });

    test('POST 201 creada:true y 200 creada:false', () async {
      final a = _adaptador(201, _cuerpo(creada: true));
      final r = await _repo(a).guardar(_datos);
      expect(a.peticiones.single.method, 'POST');
      expect(a.peticiones.single.data, {
        'costoManoObraHora': '5.00',
        'factores': {'BAJA': '1.00', 'MEDIA': '1.25', 'ALTA': '1.50'},
      });
      expect(r.creada, isTrue);
      expect(r.configuracion.vigente.id, 'v2');

      final igual = await _repo(_adaptador(200, _cuerpo(creada: false)))
          .guardar(_datos);
      expect(igual.creada, isFalse);
    });

    test('respuesta con otra forma → RESPUESTA_INVALIDA', () async {
      await expectLater(
        _repo(_adaptador(200, {'vigente': 'x'})).obtener(),
        throwsA(same(respuestaInvalidaCatalogo)),
      );
      await expectLater(
        _repo(_adaptador(201, _cuerpo())).guardar(_datos),
        throwsA(same(respuestaInvalidaCatalogo)),
      );
      await expectLater(
        _repo(_adaptador(200, {'historial': 3})).obtener(),
        throwsA(same(respuestaInvalidaCatalogo)),
      );
    });
  });

  group('ValidacionesPrecios', () {
    test('tarifa', () {
      expect(ValidacionesPrecios.tarifa(''), 'Escribe el costo por hora.');
      expect(ValidacionesPrecios.tarifa('5,5'), contains('punto'));
      expect(ValidacionesPrecios.tarifa('abc'), contains('número válido'));
      expect(ValidacionesPrecios.tarifa('5.555'), contains('2 decimales'));
      expect(ValidacionesPrecios.tarifa('0'), contains('mayor que 0'));
      expect(ValidacionesPrecios.tarifa('10000'), contains('9999.99'));
      expect(ValidacionesPrecios.tarifa(' 5.5 '), isNull);
    });

    test('factor entre 0.50 y 5.00', () {
      expect(ValidacionesPrecios.factor(null), 'Escribe el factor.');
      expect(ValidacionesPrecios.factor('0.49'), contains('0.50 y 5.00'));
      expect(ValidacionesPrecios.factor('5.01'), contains('0.50 y 5.00'));
      expect(ValidacionesPrecios.factor('0.5'), isNull);
      expect(ValidacionesPrecios.factor('5'), isNull);
    });

    test('orden BAJA ≤ MEDIA ≤ ALTA (iguales permitidos)', () {
      expect(ValidacionesPrecios.orden(p('1'), p('1'), p('1')), isEmpty);
      expect(ValidacionesPrecios.orden(p('1.30'), p('1.25'), p('1.20')), {
        'MEDIA': ValidacionesPrecios.mensajeOrdenMedia,
        'ALTA': ValidacionesPrecios.mensajeOrdenAlta,
      });
    });
  });
}
