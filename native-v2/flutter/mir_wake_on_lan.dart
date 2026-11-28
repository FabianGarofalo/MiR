// MiR | Despertar equipos mediante Wake-on-LAN.
// No modifica el servicio receptor ni consulta contraseñas.
// La entrega LAN funciona con paquetes UDP broadcast al puerto 9.
// Para equipos fuera de la LAN se necesita una ruta VPN/broadcast o un
// dispositivo puente encendido en esa LAN; el servidor de ID no reenvía WoL.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:path_provider/path_provider.dart';

class MiRWakeResult {
  const MiRWakeResult(this.id, {required this.viaMac});
  final String id;
  final bool viaMac;
}

class MiRMagicPacket {
  static String normalizeMac(String value) {
    final cleaned =
        value.toUpperCase().replaceAll(':', '').replaceAll('-', '').replaceAll('.', '').replaceAll(' ', '');
    if (!RegExp(r'^[0-9A-F]{12}$').hasMatch(cleaned)) {
      throw const FormatException(
          'Ingresá una dirección MAC válida (ejemplo: 00:11:22:33:44:55).');
    }
    final bytes = <int>[
      for (var i = 0; i < 12; i += 2)
        int.parse(cleaned.substring(i, i + 2), radix: 16),
    ];
    if (bytes.every((byte) => byte == 0) ||
        bytes.every((byte) => byte == 255) ||
        bytes.first.isOdd) {
      throw const FormatException(
          'La MAC debe identificar una placa de red individual.');
    }
    return [
      for (var i = 0; i < 12; i += 2) cleaned.substring(i, i + 2),
    ].join(':');
  }

  static Uint8List create(String mac) {
    final normalized = normalizeMac(mac).replaceAll(':', '');
    final address = <int>[
      for (var i = 0; i < 12; i += 2)
        int.parse(normalized.substring(i, i + 2), radix: 16),
    ];
    final packet = Uint8List(102);
    packet.fillRange(0, 6, 0xff);
    for (var i = 0; i < 16; i++) {
      packet.setRange(6 + (i * 6), 12 + (i * 6), address);
    }
    return packet;
  }

  /// Enviar no significa que el equipo haya despertado.
  static Future<void> sendLocalBroadcast(String mac) async {
    final packet = create(mac);
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      socket.broadcastEnabled = true;
      for (var attempt = 0; attempt < 3; attempt++) {
        final sent = socket.send(
          packet,
          InternetAddress('255.255.255.255'),
          9,
        );
        if (sent != packet.length) {
          throw const SocketException(
              'Windows no pudo enviar el paquete Wake-on-LAN completo.');
        }
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
    } finally {
      socket.close();
    }
  }
}

class MiRWakeSavedDevices {
  static const _fileName = 'mir_wol_lan_devices.json';

  static Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(directory.path + Platform.pathSeparator + _fileName);
  }

  static Future<Map<String, String>> _read() async {
    final file = await _file();
    if (!await file.exists()) return {};
    if (await file.length() > 65536) {
      throw const FormatException('La agenda Wake-on-LAN es demasiado grande.');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      throw const FormatException('La agenda Wake-on-LAN no es válida.');
    }
    final records = <String, String>{};
    for (final entry in decoded.entries) {
      if (entry.key is String && entry.value is String) {
        records[entry.key as String] = entry.value as String;
      }
    }
    return records;
  }

  static Future<String?> lookup(String id) async {
    final devices = await _read();
    return devices[id.trim()];
  }

  static Future<void> remember(String id, String mac) async {
    final key = id.trim();
    if (key.isEmpty || key.length > 128) {
      throw const FormatException('Ingresá el ID del equipo remoto.');
    }
    final devices = await _read();
    if (devices.length >= 100 && !devices.containsKey(key)) {
      throw const FormatException(
          'La agenda WoL alcanzó su límite de 100 equipos.');
    }
    devices[key] = MiRMagicPacket.normalizeMac(mac);
    final file = await _file();
    // La agenda contiene exclusivamente ID y MAC. Nunca guarda contraseñas.
    await file.writeAsString(jsonEncode(devices), flush: true);
  }
}

// El usuario solo introduce el ID. La MAC se resuelve en los equipos que
// el motor ya descubrió en la LAN; nunca se pide como requisito visible.
// IMPORTANTE: un ID de Internet no da acceso directo a la LAN de una PC dormida.
class MiRWakeLanDiscovery {
  // El motor RustDesk devuelve una colección JSON de pares descubiertos.
  // Verificar MAC conocida ANTES de llamar mainWol: esa función es void
  // y, si el ID falta, no informa error al usuario.
  static bool hasLanAddress(String raw, String id) {
    try {
      final decoded = jsonDecode(raw);
      dynamic peers = decoded;
      if (decoded is Map) peers = decoded['peers'] ?? decoded['Peers'];
      if (peers is! List) return false;
      for (final entry in peers) {
        if (entry is! Map || entry['id']?.toString() != id) continue;
        final macs = entry['ip_mac'] ?? entry['ipMac'];
        if (macs is! Map) return false;
        for (final mac in macs.values) {
          if (mac is String) {
            try {
              MiRMagicPacket.normalizeMac(mac);
              return true;
            } on FormatException {
              // MAC ausente o inválida; continuar con otras interfaces.
            }
          }
        }
      }
    } catch (_) {
      return false;
    }
    return false;
  }

}

class MiRWakeDialog extends StatefulWidget {
  const MiRWakeDialog({super.key, required this.initialId});
  final String initialId;

  @override
  State<MiRWakeDialog> createState() => _MiRWakeDialogState();
}

class _MiRWakeDialogState extends State<MiRWakeDialog> {
  late final TextEditingController _id;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _id = TextEditingController(text: widget.initialId.trim());
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }


  Future<void> _wakeById() async {
    final id = _id.text.trim();
    if (id.isEmpty) {
      setState(() => _error = 'Ingresá el ID de MiR del equipo.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final knownPeers = await bind.mainGetLanPeers();
      if (!MiRWakeLanDiscovery.hasLanAddress(knownPeers, id)) {
        if (!mounted) return;
        setState(() => _error =
          'MiR todavía no conoce la configuración de red de este equipo. '
          'Con ambos equipos encendidos y en la misma red, conectalos al menos '
          'una vez y permití el descubrimiento local. Después podrás '
          'despertarlo usando solamente su ID.');
        return;
      }
      // El FFI usa el ID y la MAC almacenada internamente en LanPeers.
      // No requiere que el usuario introduzca ni gestione la MAC.
      bind.mainWol(id: id);
      if (mounted) {
        Navigator.of(context).pop(MiRWakeResult(id, viaMac: false));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
          'No fue posible enviar la señal. Verificá que la PC esté '
          'en la misma red local y volvé a intentarlo.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(children: [
        Icon(Icons.power_settings_new_rounded, size: 22),
        SizedBox(width: 10),
        Flexible(child: Text('Despertar equipo')),
      ]),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ingresá el ID de MiR del equipo que querés despertar. '
                'MiR utilizará sus datos de red guardados automáticamente.'),
            const SizedBox(height: 15),
            TextField(
              controller: _id,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'ID del equipo en MiR',
                hintText: 'ID del equipo remoto',
              ),
              onSubmitted: (_) => _wakeById(),
            ),
            const SizedBox(height: 12),
            const Text('Disponible para equipos conocidos en la misma red local. '
                'Para despertar desde otra red hace falta un puente autorizado '
                'o una VPN compatible con Wake-on-LAN.',
                style: TextStyle(fontSize: 12)),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(
                color: Theme.of(context).colorScheme.error, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _wakeById,
          icon: _busy
              ? const SizedBox(width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.power_settings_new_rounded, size: 18),
          label: const Text('Despertar'),
        ),
      ],
    );
  }
}
