# MiR Server v0.1 — Arquitectura y restricciones

## Objetivo
Dejar de usar el servidor público de RustDesk sin contratar VPS ni servidor externo. Conservar acceso por ID en Windows y Android usando RustDesk Server OSS 1.1.16 (hbbs + hbbr) en una PC participante.

## Componentes
- Windows x64: hbbs 21115/TCP + 21116/TCP/UDP, hbbr 21117/TCP, tareas de arranque con SYSTEM y directorio de claves compartido en ProgramData/MiR/Server. Encriptación con -k _. Nunca publicar id_ed25519; entregar únicamente id_ed25519.pub a clientes.
- Hostinger Cloud Startup: un endpoint PHP 8.1+ bajo HTTPS recibe un heartbeat HMAC SHA-256 y devuelve únicamente IP o DNS del servidor y clave pública. No transporta paquetes de sesión ni ejecuta hbbs/hbbr.
- Windows/Android MiR: ambos clientes deben configurar servidor de ID y clave pública de la misma identidad. La versión actual ya ofrece el diálogo «ID/Relay Server», pero automatizar esa configuración es todavía trabajo separado.
- Failover entre PC: NO automático. Hace falta sincronizar de modo seguro identidad, comprobar puertos y evitar dos hbbs con misma identidad activos a la vez.

## Limitaciones
Una PC servidora debe permanecer encendida y ser accesible desde redes externas para habilitar sesiones por Internet. NAT, CGNAT y routers sin redirección pueden impedirlo. La IP estática del Cloud Startup no resuelve ese requisito. Si no existe conectividad entrante, la solución no puede garantizar conexión por ID vía Internet. No usar servidores públicos RustDesk como fallback oculto.

## Alcance del paquete local MiR_Server_v0.1
Scripts PowerShell para descargar y verificar los ejecutables oficiales, instalar/quitar tareas y reglas de firewall, diagnosticar puertos, exportar la clave pública, preparar un heartbeat firmado y un módulo PHP/HTTPS del coordinador. El coordinador rechaza el cambio de clave sin intervención y expira después de 300 s. Se probó su lógica PHP local; NO se validó en Hostinger ni en Windows real.

## Documentación upstream
- https://rustdesk.com/docs/es/self-host/index.html
- https://rustdesk.com/docs/en/self-host/client-configuration/
- https://github.com/rustdesk/rustdesk-server/releases/tag/1.1.16

## Próxima validación necesaria
Instalar en una PC Windows autorizada, confirmar tareas y puertos, probar registro de Android y otro Windows en LAN y finalmente probar desde una red externa independiente. Solo entonces migrar la configuración productiva de MiR y habilitar coordinación PHP.
