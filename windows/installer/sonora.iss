; Instalador de Sonora para Windows (Inno Setup 6).
; Se instala para el usuario actual, sin pedir permisos de administrador.
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef Build
  #define Build "0"
#endif
#define SrcDir "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{6C1C3E3B-5C9B-4C55-9E0E-50A0F7A1C2D1}
AppName=Sonora
AppVersion={#AppVersion} (build {#Build})
AppPublisher=Sonora
AppPublisherURL=https://github.com/JISB2812/sonora
DefaultDirName={localappdata}\Programs\Sonora
DefaultGroupName=Sonora
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\dist-installer
OutputBaseFilename=sonora-windows-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\sonora.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=force
RestartApplications=no
MinVersion=10.0
SetupLogging=yes

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear un acceso directo en el escritorio"; GroupDescription: "Accesos directos:"

[Files]
Source: "{#SrcDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
; Tamaño y lugar de la ventana: se borran al desinstalar.
Root: HKCU; Subkey: "Software\Sonora"; Flags: uninsdeletekey

[Icons]
Name: "{group}\Sonora"; Filename: "{app}\sonora.exe"
Name: "{group}\Desinstalar Sonora"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Sonora"; Filename: "{app}\sonora.exe"; Tasks: desktopicon

[Code]
{ Una Sonora que quedó abierta (aun sin ventana) bloquea sus archivos y la
  instalación fallaba con "Acceso denegado": se cierra antes de copiar. }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  R: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM sonora.exe', '', SW_HIDE, ewWaitUntilTerminated, R);
  if R = 0 then
    Sleep(1500);
  Result := '';
end;

[Run]
Filename: "{app}\sonora.exe"; Description: "Abrir Sonora"; Flags: nowait postinstall skipifsilent
; Tras una actualización automática (modo silencioso) se vuelve a abrir sola.
Filename: "{app}\sonora.exe"; Flags: nowait; Check: WizardSilent
