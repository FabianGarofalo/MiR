; MiR V2 — instalador candidato a prueba. NO realiza migraciones del servicio receptor.
; Requiere /DSourceDir=... al invocar ISCC. Preserva licencias en el paquete.
#ifndef SourceDir
  #error "Es obligatorio proporcionar SourceDir"
#endif

#define MyAppName "MiR"
#define MyVersion "2.7.1-preview"
#define MyPublisher "EcoEtika S.A.S."
#define AppExecutable "MiR.exe"

[Setup]
AppId={{971D5EA3-0B64-408D-9D10-566C42E51265}
AppName={#MyAppName}
AppVersion={#MyVersion}
AppVerName={#MyAppName} {#MyVersion}
AppPublisher={#MyPublisher}
AppPublisherURL=https://www.ecoetika.com/
DefaultDirName={autopf}\MiR
DefaultGroupName=MiR
OutputDir={#SourceDir}\..
OutputBaseFilename=MiR_V2_Instalador_PREVIEW_SIN_FIRMA
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
SetupIconFile={#SourceDir}\MiR.ico
UninstallDisplayIcon={app}\{#AppExecutable}
Uninstallable=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
LicenseFile={#SourceDir}\LICENCE
ChangesAssociations=no
; Un servicio MiR puede mantener DLLs cargadas durante la actualización.
; No interrumpir conexiones remotas: reemplazar los archivos bloqueados al reiniciar.
CloseApplications=no
RestartApplications=no

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs restartreplace

[Icons]
Name: "{autoprograms}\MiR"; Filename: "{app}\{#AppExecutable}"; IconFilename: "{app}\MiR.ico"
Name: "{autoprograms}\MiR - Verificar acceso antes del PIN"; Filename: "{app}\MiR_Verificar_PreLogin.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\MiR.ico"
Name: "{autoprograms}\MiR - Activar receptor (administrador)"; Filename: "{app}\MiR_Activar_Receptor.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\MiR.ico"
Name: "{autodesktop}\MiR"; Filename: "{app}\{#AppExecutable}"; IconFilename: "{app}\MiR.ico"; Tasks: desktopicon

[Tasks]
Name: desktopicon; Description: "Crear acceso directo en el escritorio"; GroupDescription: "Opciones adicionales:"; Flags: unchecked
Name: activar_receptor; Description: "Activar receptor de acceso desatendido en esta computadora (requiere pruebas locales)"; GroupDescription: "Opciones adicionales:"; Flags: unchecked

[Run]
Filename: "{app}\MiR_Activar_Receptor.cmd"; Description: "Configurar receptor MiR con autorización local"; Tasks: activar_receptor; Flags: postinstall skipifsilent
Filename: "{app}\{#AppExecutable}"; Description: "Iniciar MiR"; Flags: nowait postinstall skipifsilent

[Code]
// Instalación y actualización: si una DLL está bloqueada por el servicio,
// Inno Setup registra su sustitución para el siguiente reinicio, sin
// detener el receptor ni forzar la desconexión durante la instalación.
// El instalador entrega el cliente y un activador opt-in del motor nativo.
// No registra servicios automaticamente. Requiere privilegios, consentimiento
// y pruebas reales antes de declarar acceso desatendido previo al PIN.

// Aviso explícito: el instalador no sustituye un receptor previo. Sin
// avisarlo, MiR podría abrir su portada nueva y seguir mostrando la ventana
// receptora azul de otra instalación.
procedure CurStepChanged(CurStep: TSetupStep);
var
  PathActual: String;
  ExistePrevio: Boolean;
begin
  if (CurStep <> ssPostInstall) or WizardSilent then
    Exit;
  ExistePrevio := RegKeyExists(HKLM, 'SYSTEM\CurrentControlSet\Services\RustDesk');
  if RegQueryStringValue(HKLM, 'SYSTEM\CurrentControlSet\Services\MiR',
       'ImagePath', PathActual) then
    if Pos(Lowercase(ExpandConstant('{app}')), Lowercase(PathActual)) = 0 then
      ExistePrevio := True;
  if ExistePrevio then
    MsgBox('El instalador instaló solamente el cliente MiR. ' +
           'No modificó el servicio receptor existente. ' +
           'Si aparece una ventana azul, esa ventana puede pertenecer ' +
           'a la instalación anterior del servicio. ' +
           'No desinstales ni reemplaces el servicio sin un ' +
           'migrador nativo compatible y probado.', mbInformation, MB_OK)
  else
    MsgBox('Se instaló el cliente MiR. El acceso desatendido ANTES ' +
           'de iniciar sesión requiere un receptor nativo validado. ' +
           'Podés activar el servicio desde el menú Inicio > MiR - Activar receptor, con acceso físico a la PC. El instalador no registra servicios automáticamente.', mbInformation, MB_OK);
end;

// Protección: si el servicio receptor usa archivos bajo MiR, impedimos una
// desinstalación que dejaría ese servicio apuntando a un ejecutable eliminado.
function ReceptorDependeDeMiR(const NombreServicio: String): Boolean;
var
  Ruta: String;
begin
  Result := False;
  if RegQueryStringValue(HKLM,
       'SYSTEM\CurrentControlSet\Services\' + NombreServicio,
       'ImagePath', Ruta) then
    Result := Pos(Lowercase(ExpandConstant('{app}')), Lowercase(Ruta)) > 0;
end;

function InitializeUninstall(): Boolean;
begin
  Result := not (
    ReceptorDependeDeMiR('RustDesk') or
    ReceptorDependeDeMiR('MiR') or
    ReceptorDependeDeMiR('MiRHost')
  );
  if not Result then
    MsgBox('El receptor remoto utiliza archivos de MiR. Para evitar perder acceso, primero desactivá el receptor de forma local y verificá una vía alternativa de conexión. La desinstalación fue cancelada.', mbError, MB_OK);
end;
