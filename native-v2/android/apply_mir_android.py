#!/usr/bin/env python3
"""MiR Android: personaliza el cliente Flutter de RustDesk 1.5.3 fijado.
Solo modifica presentación y metadatos Android; conserva FFI, protocolo,
controles remotos y la atribución AGPL del motor original.
No requiere clave de firma ni instala servicios en Windows.
"""
from __future__ import annotations
import argparse
from pathlib import Path


def patch_one(path: Path, before: str, after: str) -> None:
    source = path.read_text(encoding="utf-8")
    count = source.count(before)
    if count != 1:
        raise RuntimeError(f"Plantilla Android no coincide en {path} (encontrado {count})")
    path.write_text(source.replace(before, after, 1), encoding="utf-8")


def patch_exact(path: Path, before: str, after: str, expected: int) -> None:
    source = path.read_text(encoding="utf-8")
    found = source.count(before)
    if found != expected:
        raise RuntimeError(f"Plantilla Android no coincide en {path}: {found}, esperado {expected}")
    path.write_text(source.replace(before, after), encoding="utf-8")


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--upstream", required=True, type=Path)
    args = cli.parse_args()
    flutter = args.upstream / "flutter"
    home = flutter / "lib/mobile/pages/home_page.dart"
    connection = flutter / "lib/mobile/pages/connection_page.dart"
    manifest = flutter / "android/app/src/main/AndroidManifest.xml"
    strings = flutter / "android/app/src/main/res/values/strings.xml"
    gradle = flutter / "android/app/build.gradle"

    # Mantener intactas las acciones reales de ConnectionPage y RemotePage.
    patch_one(home,
              "    return Text(bind.mainGetAppNameSync());",
              "    return const Text('MiR', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.3));")
    patch_one(home,
              "          appBar: AppBar(\n            centerTitle: true,",
              "          appBar: AppBar(\n            backgroundColor: const Color(0xFF132629),\n            foregroundColor: const Color(0xFFEDF6F3),\n            centerTitle: true,")
    patch_one(home,
              "            selectedItemColor: MyTheme.accent, //",
              "            selectedItemColor: const Color(0xFF138268), // MiR")
    patch_one(home,
              "    return Text(bind.mainGetAppNameSync());",
              "    return const Text('MiR');") if False else None
    patch_one(connection,
              "          if (!bind.isCustomClient() && !isIOS)\n            Obx(() => _buildUpdateUI(stateGlobal.updateUrl.value)),",
              "          // MiR no debe redirigir actualizaciones al sitio del motor base.\n          // Las actualizaciones se distribuiran con paquetes MiR verificados.")
    patch_one(connection,
              "          _buildRemoteIDTextField(),",
              """          Container(
            margin: const EdgeInsets.only(bottom: 12, top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF132629),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Conectá con tu computadora',
                    style: TextStyle(color: Color(0xFF75E0C1),
                        fontWeight: FontWeight.w700, fontSize: 18)),
                SizedBox(height: 5),
                Text('Ingresá el ID de MiR de tu PC Windows. '
                     'Podés controlar la pantalla, el teclado y el mouse desde el celular.',
                     style: TextStyle(color: Color(0xFFEDF6F3), fontSize: 12)),
              ],
            ),
          ),
          _buildRemoteIDTextField(),""")
    patch_one(connection,
              "                          labelText: translate('Remote ID'),",
              "                          labelText: 'ID del equipo en MiR',")
    patch_one(manifest, 'android:label="RustDesk"', 'android:label="MiR"')
    patch_one(manifest, 'android:label="RustDesk Input"', 'android:label="MiR - Control de entrada"')
    patch_one(strings, '<string name="app_name">RustDesk</string>',
              '<string name="app_name">MiR</string>')
    patch_one(strings, 'when RustDesk screen sharing',
              'when MiR screen sharing')
    patch_one(strings, 'Keeps the RustDesk remote desktop host',
              'Keeps the MiR remote desktop host')
    patch_one(gradle, 'applicationId "com.carriez.flutter_hbb"',
              'applicationId "com.ecoetika.mir"')

    # Todas las pantallas Android, inclusive las sesiones, comparten MyTheme
    # (también barras, diálogos, controles táctiles y herramientas). Reemplazar
    # los acentos heredados del motor sin tocar su lógica de conexión.
    common = flutter / "lib/common.dart"
    for old, new in (
        ("static const Color accent = Color(0xFF0071FF);",
         "static const Color accent = Color(0xFF138268);"),
        ("static const Color accent50 = Color(0x770071FF);",
         "static const Color accent50 = Color(0x77138268);"),
        ("static const Color accent80 = Color(0xAA0071FF);",
         "static const Color accent80 = Color(0xAA138268);"),
        ("static const Color idColor = Color(0xFF00B6F0);",
         "static const Color idColor = Color(0xFF75E0C1);"),
        ("static const Color button = Color(0xFF2C8CFF);",
         "static const Color button = Color(0xFF138268);"),
        ("primary: Colors.blue, secondary: accent, background: grayBg",
         "primary: accent, secondary: accent, background: grayBg"),
        ("primary: Colors.blue,\n      secondary: accent,",
         "primary: accent,\n      secondary: accent,"),
    ):
        patch_one(common, old, new)

    # Traducir siempre los nombres visibles del producto, incluidos los
    # mensajes de sesión aportados por widgets compartidos. La atribución
    # del motor continúa visible en Acerca de (texto explícito sin translate).
    patch_one(common,
              "  return platformFFI.translate(name, localeName);",
              """  final translated = platformFFI.translate(name, localeName);
  if (isAndroid) {
    return translated.replaceAll('RustDesk', 'MiR').replaceAll('rustdesk', 'MiR');
  }
  return translated;""")

    remote = flutter / "lib/mobile/pages/remote_page.dart"
    patch_one(remote,
              "      color: MyTheme.accent,\n      child: Row(",
              "      color: const Color(0xFF132629),\n      child: Row(")
    toolbar = flutter / "lib/common/widgets/toolbar.dart"
    patch_one(toolbar,
              "              foregroundColor: Colors.blue,",
              "              foregroundColor: MyTheme.accent,")

    # Textos de producto, URLs y opciones que todavía mostraban al proveedor
    # original; conservar atribuciones de código abierto en Acerca de.
    settings = flutter / "lib/mobile/pages/settings_page.dart"
    patch_one(settings,
              "Text(translate('Keep RustDesk background service'))",
              "const Text('Mantener MiR activo en segundo plano')")
    patch_exact(settings,
                "const url = 'https://rustdesk.com/';",
                "const url = 'https://www.ecoetika.com/';", 2)
    patch_exact(settings,
                "child: Text('rustdesk.com',",
                "child: Text('ecoetika.com',", 2)
    patch_one(settings,
              "launchUrlString('https://rustdesk.com/privacy.html')",
              "launchUrlString('https://www.ecoetika.com/')")
    patch_one(settings,
              'title: Text(translate("Privacy Statement")),',
              "title: const Text('Sitio de EcoEtika'),")
    patch_one(settings,
              "title: Text(translate('About RustDesk')),",
              "title: const Text('Acerca de MiR'),")
    patch_one(settings,
              "        Text('Version: $version'),",
              """        Text('MiR para Android · Versión: $version'),
        const Text('Desarrollado por EcoEtika S.A.S.'),
        const Text('Motor remoto de código abierto basado en RustDesk '
                   '(licencia AGPL-3.0).'),""")
    # Reglas de visualización son Android-only: Windows no se modifica.
    assert "static const Color accent = Color(0xFF138268)" in common.read_text(encoding="utf-8")
    assert "color: const Color(0xFF132629)" in remote.read_text(encoding="utf-8")
    assert "Acerca de MiR" in settings.read_text(encoding="utf-8")

    # Archivos del launcher Android (base visual del usuario, no claves/servicios).
    # El icono se incorpora en un paso aparte, escalado a densidades Android.
    assert "connect(context, id)" in connection.read_text(encoding="utf-8")
    assert "RemotePage" in (flutter / "lib/mobile/pages/remote_page.dart").read_text(encoding="utf-8")
    assert 'com.ecoetika.mir' in gradle.read_text(encoding="utf-8")
    print("MiR Android: identidad, UX de conexión y applicationId integrados.")


if __name__ == "__main__":
    main()
