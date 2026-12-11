import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Enlace externo de WhatsApp `https://wa.me/<número>` para escribir a un
/// cliente. CreaFácil no tiene chat propio (fuera del alcance del DERCAS).
///
/// El servidor guarda el teléfono con `+` opcional y de 7 a 15 dígitos. wa.me
/// necesita el prefijo del país: si el número empieza por `+` se usa tal
/// cual; si es un número local de Ecuador de 10 dígitos que empieza por 0
/// (`0991234567`), se cambia el 0 por 593. `null` si no hay dígitos.
Uri? enlaceWhatsApp(String? telefono) {
  final texto = telefono?.trim() ?? '';
  var digitos = texto.replaceAll(RegExp(r'\D'), '');
  if (digitos.isEmpty) {
    return null;
  }
  if (!texto.startsWith('+') &&
      digitos.length == 10 &&
      digitos.startsWith('0')) {
    digitos = '593${digitos.substring(1)}';
  }
  return Uri.https('wa.me', '/$digitos');
}

/// Abre enlaces externos (WhatsApp) en otra pestaña.
abstract interface class AbridorEnlaces {
  /// `false` si no se pudo abrir.
  Future<bool> abrir(Uri enlace);
}

/// Implementación con url_launcher.
class AbridorEnlacesUrlLauncher implements AbridorEnlaces {
  const AbridorEnlacesUrlLauncher();

  @override
  Future<bool> abrir(Uri enlace) async {
    try {
      return await launchUrl(enlace, mode: LaunchMode.externalApplication);
    } on Object {
      return false;
    }
  }
}

final abridorEnlacesProvider = Provider<AbridorEnlaces>(
  (ref) => const AbridorEnlacesUrlLauncher(),
);
