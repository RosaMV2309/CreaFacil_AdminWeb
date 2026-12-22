import 'dart:convert';

import 'package:creafacil_admin/core/network/red.dart';
import 'package:creafacil_admin/features/catalogo/domain/precio.dart';
import 'package:creafacil_admin/features/pagos/data/pagos_repository_impl.dart';
import 'package:creafacil_admin/features/pagos/domain/pago.dart';
import 'package:creafacil_admin/features/pedidos/data/pedidos_repository_impl.dart';
import 'package:creafacil_admin/features/pedidos/domain/pedido.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/api_falsa.dart';
import '../../helpers/pagos_falso.dart';

ApiClient _api(AdaptadorHttpFalso a) => ApiClient(
  baseUrl: 'http://api.test/api/v1',
  proveedorToken: const ProveedorTokenSinSesion(),
  dio: Dio()..httpClientAdapter = a,
);

final _resumen = {
  'porcentajeAnticipo': 50,
  'anticipo': '5.16',
  'saldo': '5.15',
  'estadoAnticipo': 'EN_REVISION',
  'estadoSaldo': 'PENDIENTE',
  'anticipoConfirmado': false,
  'saldoPagado': false,
  'totalPagado': '0.00',
};

final _cliente = {
  'id': 'u1',
  'nombre': 'Ana',
  'email': 'ana@correo.test',
  'telefono': null,
};

Map<String, Object?> _pagoJson({String estado = 'PENDIENTE_REVISION'}) => {
  'id': 'g1',
  'tipo': 'ANTICIPO',
  'metodo': 'TRANSFERENCIA',
  'monto': '5.16',
  'estado': estado,
  'referencia': 'AB1234',
  'fechaPago': '2026-12-09',
  'motivoRechazo': null,
  'tieneComprobante': true,
  'creadoEn': '2026-12-09T15:00:00.000Z',
  'revisadoEn': null,
  'comentario': null,
  'registradoPor': {'id': 'u1', 'nombre': 'Ana'},
  'revisadoPor': null,
};

Map<String, Object?> _bandejaJson({String estado = 'PENDIENTE_REVISION'}) => {
  ..._pagoJson(estado: estado),
  'pedido': {'id': 'p1', 'estado': 'PENDIENTE', 'precioAcordado': '10.31'},
  'cliente': _cliente,
};

Map<String, Object?> _pagoPedidoJson() => {
  'pedidoId': 'p1',
  'estadoPedido': 'PENDIENTE',
  'precioAcordado': '10.31',
  ..._resumen,
  'ocupaAgenda': false,
  'plazoAnticipoHoras': 48,
  'anticipoVenceEn': '2026-12-12T14:00:00.000Z',
  'anticipoVencido': true,
  'politicaDevolucion': null,
  'cliente': _cliente,
  'pagosRegistrados': [_pagoJson()],
};

Map<String, Object?> _configJson() => {
  'configurada': true,
  'banco': 'Banco Pichincha',
  'tipoCuenta': 'AHORROS',
  'numeroCuenta': '0000000000',
  'titular': '[newman] Titular',
  'cedulaTitular': '1700000001',
  'porcentajeAnticipo': 50,
  'plazoAnticipoHoras': null,
  'politicaDevolucion': null,
  'actualizadaPor': {'id': 'a1', 'nombre': 'Rosa'},
  'actualizadaEn': '2026-12-10T15:00:00.000Z',
};

void main() {
  group('Cédula (función pura; el servidor también valida)', () {
    test('válidas', () {
      expect(esCedulaValida('1700000001'), isTrue);
      expect(esCedulaValida(' 1700000001 '), isTrue);
      expect(esCedulaValida('0102030405'), isFalse);
      expect(esCedulaValida('3000000000'), isFalse);
    });

    test(
      'inválidas: dígito verificador, provincia, tercer dígito, formato',
      () {
        expect(esCedulaValida('1700000002'), isFalse);
        expect(esCedulaValida('2500000001'), isFalse);
        expect(esCedulaValida('0000000000'), isFalse);
        expect(esCedulaValida('1760000001'), isFalse);
        expect(esCedulaValida('170000000'), isFalse);
        expect(esCedulaValida('17000000a1'), isFalse);
        expect(esCedulaValida(''), isFalse);
      },
    );

    test('provincia 30 y dígito verificador 0', () {
      // 30 0 0 0 0 0 0 0 · suma = 3*2 + 0 = 6 → verificador 4.
      expect(esCedulaValida('3000000004'), isTrue);
      // 11 0 0 0 0 0 0 0 · suma = 2 + 1 = 3 → 7; con 9 en la 9.ª: 3+9=12 → 8.
      expect(esCedulaValida('1100000007'), isTrue);
      // Suma múltiplo de 10 → verificador 0: 1·2 + 8 = 10.
      expect(esCedulaValida('1800000000'), isTrue);
    });
  });

  group('Validaciones', () {
    test('configuración', () {
      expect(ValidacionesPagos.banco('B'), isNotNull);
      expect(ValidacionesPagos.banco('Banco Pichincha'), isNull);
      expect(ValidacionesPagos.tipoCuenta(null), isNotNull);
      expect(ValidacionesPagos.tipoCuenta(TipoCuenta.ahorros), isNull);
      expect(ValidacionesPagos.numeroCuenta('12345'), isNotNull);
      expect(ValidacionesPagos.numeroCuenta('0000000000'), isNull);
      expect(ValidacionesPagos.titular('Ab'), isNotNull);
      expect(ValidacionesPagos.titular('[newman] Titular'), isNull);
      expect(ValidacionesPagos.cedula(''), 'Escribe la cédula del titular.');
      expect(ValidacionesPagos.cedula('1700000002'), contains('verificador'));
      expect(ValidacionesPagos.cedula('1700000001'), isNull);
      expect(ValidacionesPagos.porcentaje('0'), isNotNull);
      expect(ValidacionesPagos.porcentaje('101'), isNotNull);
      expect(ValidacionesPagos.porcentaje('50'), isNull);
      expect(ValidacionesPagos.plazo(''), isNull);
      expect(ValidacionesPagos.plazo('0'), isNotNull);
      expect(ValidacionesPagos.plazo('8761'), isNotNull);
      expect(ValidacionesPagos.plazo('48'), isNull);
      expect(ValidacionesPagos.politica('x' * 2001), isNotNull);
      expect(ValidacionesPagos.politica(null), isNull);
    });

    test('pagos: referencia, comentario, motivo y fecha', () {
      expect(normalizarReferencia('ab-12 34'), 'AB1234');
      expect(ValidacionesPagos.referencia(''), contains('Escribe'));
      expect(ValidacionesPagos.referencia('a-1'), contains('entre 4 y 30'));
      expect(ValidacionesPagos.referencia('ab-12 34'), isNull);
      expect(ValidacionesPagos.comentario('x' * 501), isNotNull);
      expect(ValidacionesPagos.comentario(null), isNull);
      expect(ValidacionesPagos.motivo('no'), contains('al menos 5'));
      expect(ValidacionesPagos.motivo('x' * 501), contains('500'));
      expect(ValidacionesPagos.motivo('Comprobante ilegible'), isNull);
      final hoy = DateTime(2026, 12, 10, 10);
      expect(ValidacionesPagos.fechaPago(null, hoy: hoy), contains('Escribe'));
      expect(
        ValidacionesPagos.fechaPago(DateTime(2026, 12, 11), hoy: hoy),
        contains('posterior a hoy'),
      );
      expect(
        ValidacionesPagos.fechaPago(DateTime(2025, 12, 9), hoy: hoy),
        contains('anterior al 10/12/2025'),
      );
      expect(
        ValidacionesPagos.fechaPago(DateTime(2026, 12, 10), hoy: hoy),
        isNull,
      );
    });
  });

  group('Modelos y cuerpos', () {
    test('resumen 4.8a: lee los campos de los abonos del servidor', () {
      final r = PagosModelos.resumen({
        ..._resumen,
        'minimo': '5.16',
        'totalEnRevision': '2.00',
        'saldoPendiente': '9.31',
        'maximoPermitido': '7.31',
        'faltaParaMinimo': '4.16',
        'totalPagado': '1.00',
      });
      expect(r.minimo, Precio.intentar('5.16'));
      expect(r.totalEnRevision, Precio.intentar('2.00'));
      expect(r.saldoPendiente, Precio.intentar('9.31'));
      expect(r.maximoPermitido, Precio.intentar('7.31'));
      expect(r.faltaParaMinimo, Precio.intentar('4.16'));
      expect(r.puedeAbonar, isTrue);
      // Sugerido = lo que falta para el mínimo (menor que el máximo).
      expect(r.montoSugerido, Precio.intentar('4.16'));
      expect(r.esParcial(Precio.intentar('4.15')!), isTrue);
      expect(r.esParcial(Precio.intentar('4.16')!), isFalse);
    });

    test('resumen sin campos nuevos (servidor anterior): usa los antiguos', () {
      final r = PagosModelos.resumen({
        ..._resumen,
        'estadoAnticipo': 'PENDIENTE',
      });
      expect(r.minimo, Precio.intentar('5.16'));
      expect(r.totalEnRevision, const Precio.centavos(0));
      expect(r.maximoPermitido, Precio.intentar('5.16'));
      expect(r.faltaParaMinimo, Precio.intentar('5.16'));
      final s = PagosModelos.resumen({
        ..._resumen,
        'estadoAnticipo': 'CONFIRMADO',
        'anticipoConfirmado': true,
      });
      expect(s.maximoPermitido, Precio.intentar('5.15'));
      expect(s.saldoPendiente, Precio.intentar('5.15'));
      expect(s.faltaParaMinimo, const Precio.centavos(0));
      final pagado = PagosModelos.resumen({
        ..._resumen,
        'estadoAnticipo': 'CONFIRMADO',
        'estadoSaldo': 'PAGADO',
        'anticipoConfirmado': true,
        'saldoPagado': true,
      });
      expect(pagado.puedeAbonar, isFalse);
      expect(pagado.saldoPendiente, const Precio.centavos(0));
    });

    test('sugerido y parcial: solo seleccionan y comparan', () {
      // Mínimo alcanzado → el máximo.
      final alcanzado = resumenPrueba(
        estadoAnticipo: EstadoAnticipo.confirmado,
        total: '19.32',
      );
      expect(alcanzado.montoSugerido, Precio.intentar('19.31'));
      expect(alcanzado.esParcial(Precio.intentar('1.00')!), isFalse);
      // Lo en revisión deja el máximo por debajo de lo que falta → el máximo.
      final tope = resumenPrueba(enRevision: '30.00');
      expect(tope.maximoPermitido, Precio.intentar('8.63'));
      expect(tope.montoSugerido, Precio.intentar('8.63'));
      expect(TipoPago.desdeApi('ABONO'), TipoPago.abono);
      final cancelado = pagoPedidoPrueba(estadoPedido: EstadoPedido.cancelado);
      expect(cancelado.puedeRegistrar, isFalse);
      expect(pagoPedidoPrueba().puedeRegistrar, isTrue);
    });

    test('validación del monto del abono', () {
      final max = Precio.intentar('10.00')!;
      expect(ValidacionesPagos.monto('', maximo: max), contains('Escribe'));
      expect(ValidacionesPagos.monto('1,5', maximo: max), contains('punto'));
      expect(ValidacionesPagos.monto('abc', maximo: max), contains('válido'));
      expect(ValidacionesPagos.monto('1.234', maximo: max), contains('2 dec'));
      expect(ValidacionesPagos.monto('0', maximo: max), contains('mayor'));
      expect(
        ValidacionesPagos.monto('10.01', maximo: max),
        contains('no puede superar \$ 10,00'),
      );
      expect(ValidacionesPagos.monto('10', maximo: max), isNull);
      expect(ValidacionesPagos.monto(' 0.01 ', maximo: max), isNull);
    });

    test('cuerpos: configuración, pago admin y pago final', () {
      const datos = DatosConfiguracionPagos(
        banco: ' Banco Pichincha ',
        tipoCuenta: TipoCuenta.corriente,
        numeroCuenta: '0000000000',
        titular: '[newman] Titular',
        cedulaTitular: '1700000001',
        porcentajeAnticipo: 40,
        politicaDevolucion: '  ',
      );
      expect(datos.aJson(), {
        'banco': 'Banco Pichincha',
        'tipoCuenta': 'CORRIENTE',
        'numeroCuenta': '0000000000',
        'titular': '[newman] Titular',
        'cedulaTitular': '1700000001',
        'porcentajeAnticipo': 40,
        'plazoAnticipoHoras': null,
        'politicaDevolucion': null,
      });
      final efectivo = DatosPagoAdmin(
        metodo: MetodoPago.efectivo,
        monto: Precio.intentar('5.15')!,
        fechaPago: DateTime(2026, 12, 10),
        referencia: 'no se envía',
        comentario: ' Pagó en el local ',
      );
      // Sin `tipo`: el servidor registra un ABONO.
      expect(efectivo.aJson(), {
        'monto': '5.15',
        'fechaPago': '2026-12-10',
        'comentario': 'Pagó en el local',
      });
      final transferencia = DatosPagoAdmin(
        metodo: MetodoPago.transferencia,
        monto: Precio.intentar('5.16')!,
        fechaPago: DateTime(2026, 12, 9),
        referencia: ' ab-12 ',
      );
      expect(transferencia.aJson()['referencia'], 'ab-12');
      expect(
        DatosCambioEstado(
          estado: EstadoPedido.entregado,
          pagoSaldo: DatosPagoSaldo(
            metodo: MetodoPago.transferencia,
            fechaPago: DateTime(2026, 12, 11),
            referencia: '123456',
          ),
        ).aJson(),
        {
          'estado': 'ENTREGADO',
          'pagoSaldo': {
            'metodo': 'TRANSFERENCIA',
            'fechaPago': '2026-12-11',
            'referencia': '123456',
          },
        },
      );
      expect(
        DatosPagoSaldo(
          metodo: MetodoPago.efectivo,
          fechaPago: DateTime(2026, 12, 11),
          referencia: '123456',
        ).aJson(),
        {'metodo': 'EFECTIVO', 'fechaPago': '2026-12-11'},
      );
      // pagoSaldo solo viaja con ENTREGADO.
      expect(
        DatosCambioEstado(
          estado: EstadoPedido.listo,
          pagoSaldo: DatosPagoSaldo(
            metodo: MetodoPago.efectivo,
            fechaPago: DateTime(2026, 12, 11),
          ),
        ).aJson(),
        {'estado': 'LISTO'},
      );
    });

    test('valores desconocidos → FormatException', () {
      expect(() => TipoPago.desdeApi('X'), throwsFormatException);
      expect(() => MetodoPago.desdeApi('X'), throwsFormatException);
      expect(() => EstadoPago.desdeApi('X'), throwsFormatException);
      expect(() => EstadoAnticipo.desdeApi('X'), throwsFormatException);
      expect(() => EstadoSaldo.desdeApi('X'), throwsFormatException);
      expect(() => TipoCuenta.desdeApi('X'), throwsFormatException);
      expect(TipoCuenta.desdeApi(null), isNull);
      expect(
        () => PagosModelos.pago({..._pagoJson(), 'registradoPor': null}),
        throwsFormatException,
      );
      expect(
        () => PagosModelos.resumen({..._resumen, 'saldoPagado': 'no'}),
        throwsFormatException,
      );
    });

    test('vista de pedido con pagos, ocupaAgenda y avisoPagos', () {
      final p = PedidosModelos.detalle({
        'id': 'p1',
        'estado': 'ENTREGADO',
        'cliente': _cliente,
        'servicio': null,
        'precioAcordado': '10.31',
        'fechaInicio': '2026-12-15',
        'fechaEntregaPrevista': '2026-12-20',
        'duracionEstimadaDias': 6,
        'cotizacionId': null,
        'solicitudId': null,
        'entregadoEn': null,
        'creadoEn': '2026-12-10T14:00:00.000Z',
        'actualizadoEn': '2026-12-10T15:00:00.000Z',
        'notas': null,
        'historial': <Object?>[],
        'pagos': _resumen,
        'ocupaAgenda': true,
        'anticipoVenceEn': null,
        'anticipoVencido': false,
        'avisoPagos': ['El saldo de \$ 5.15 queda pendiente.'],
      });
      expect(p.pagos!.estadoAnticipo, EstadoAnticipo.enRevision);
      expect(p.ocupaAgenda, isTrue);
      expect(p.avisoPagos, ['El saldo de \$ 5.15 queda pendiente.']);
    });
  });

  group('PagosRepositoryImpl (rutas y JSON del PR #20)', () {
    test('configuración: GET y PUT', () async {
      final a = AdaptadorHttpFalso(
        (o) async => respuestaJson(200, _configJson()),
      );
      final repo = PagosRepositoryImpl(_api(a));
      final c = await repo.obtenerConfiguracion();
      expect(a.peticiones.last.path, endsWith('/admin/configuracion-pagos'));
      expect(c.configurada, isTrue);
      expect(c.tipoCuenta, TipoCuenta.ahorros);
      expect(c.actualizadaPor, 'Rosa');
      await repo.guardarConfiguracion(
        const DatosConfiguracionPagos(
          banco: 'Banco Pichincha',
          tipoCuenta: TipoCuenta.ahorros,
          numeroCuenta: '0000000000',
          titular: '[newman] Titular',
          cedulaTitular: '1700000001',
          porcentajeAnticipo: 50,
          plazoAnticipoHoras: 24,
        ),
      );
      expect(a.peticiones.last.method, 'PUT');
      expect(a.peticiones.last.data, containsPair('plazoAnticipoHoras', 24));
    });

    test('configuración vacía', () async {
      final a = AdaptadorHttpFalso(
        (o) async => respuestaJson(200, {
          'configurada': false,
          'banco': 'Banco Pichincha',
          'tipoCuenta': null,
          'numeroCuenta': null,
          'titular': null,
          'cedulaTitular': null,
          'porcentajeAnticipo': 50,
          'plazoAnticipoHoras': null,
          'politicaDevolucion': null,
          'actualizadaPor': null,
          'actualizadaEn': null,
        }),
      );
      final c = await PagosRepositoryImpl(_api(a)).obtenerConfiguracion();
      expect(c.configurada, isFalse);
      expect(c.tipoCuenta, isNull);
      expect(c.porcentajeAnticipo, 50);
    });

    test('pago del pedido y registrar efectivo / transferencia', () async {
      final a = AdaptadorHttpFalso(
        (o) async =>
            respuestaJson(o.method == 'POST' ? 201 : 200, _pagoPedidoJson()),
      );
      final repo = PagosRepositoryImpl(_api(a));
      final p = await repo.pagoDePedido('p1');
      expect(a.peticiones.last.path, endsWith('/admin/pedidos/p1/pago'));
      expect(p.anticipoVencido, isTrue);
      expect(p.plazoAnticipoHoras, 48);
      expect(p.pagos.single.registradoPor.nombre, 'Ana');
      for (final m in MetodoPago.values) {
        await repo.registrar(
          'p1',
          DatosPagoAdmin(
            metodo: m,
            monto: Precio.intentar('5.15')!,
            fechaPago: DateTime(2026, 12, 10),
            referencia: '123456',
          ),
        );
        expect(
          a.peticiones.last.path,
          endsWith('/admin/pedidos/p1/pagos/${m.api.toLowerCase()}'),
        );
      }
    });

    test('bandeja, confirmar, rechazar y comprobante', () async {
      final a = AdaptadorHttpFalso((o) async {
        if (o.path.endsWith('/comprobante')) {
          return respuestaJson(200, {
            'url': 'https://api.test/c.png',
            'caducaEn': '2026-12-10T15:05:00.000Z',
          });
        }
        if (o.method == 'PATCH') {
          return respuestaJson(200, _bandejaJson(estado: 'CONFIRMADO'));
        }
        return respuestaJson(200, {
          'datos': [_bandejaJson()],
          'paginacion': {
            'pagina': 1,
            'porPagina': 20,
            'total': 1,
            'totalPaginas': 1,
          },
        });
      });
      final repo = PagosRepositoryImpl(_api(a));
      final lista = await repo.listar(
        estado: EstadoPago.pendienteRevision,
        tipo: TipoPago.anticipo,
      );
      expect(a.peticiones.last.queryParameters, {
        'pagina': 1,
        'porPagina': 20,
        'estado': 'PENDIENTE_REVISION',
        'tipo': 'ANTICIPO',
      });
      expect(lista.datos.single.pedidoId, 'p1');
      expect(lista.datos.single.cliente.nombre, 'Ana');
      await repo.confirmar('g1');
      expect(a.peticiones.last.path, endsWith('/admin/pagos/g1/confirmar'));
      expect(a.peticiones.last.data, isNull);
      await repo.rechazar('g1', '  Ilegible  ');
      expect(a.peticiones.last.path, endsWith('/admin/pagos/g1/rechazar'));
      expect(a.peticiones.last.data, {'motivo': 'Ilegible'});
      final e = await repo.comprobante('g1');
      expect(e.url, 'https://api.test/c.png');
      expect(e.caducaEn, DateTime.utc(2026, 12, 10, 15, 5));
    });

    test('JSON inesperado → error claro', () async {
      final a = AdaptadorHttpFalso(
        (o) async => respuestaJson(200, {'otra': jsonEncode('cosa')}),
      );
      await expectLater(
        PagosRepositoryImpl(_api(a)).pagoDePedido('p1'),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
