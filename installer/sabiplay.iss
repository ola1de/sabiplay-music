; SabiPlay Music — Inno Setup installer script
; ============================================================================
; Packages the Flutter Windows release build:
;   build\windows\x64\runner\Release\
; into a standard Windows installer with a Start Menu entry and an optional
; desktop shortcut.
;
; Build locally (Windows, Inno Setup 6 installed):
;   1. flutter build windows --release
;   2. iscc installer\sabiplay.iss        (run from the repo root)
; Output: installer\Output\SabiPlayMusic-Setup.exe
;
; In CI this runs in .github/workflows/build-windows.yml as an optional,
; continue-on-error step — the portable zip is uploaded regardless.
;
; NOTE: The executable name below (sabiplay_music.exe) must match the
; BINARY_NAME set in windows/CMakeLists.txt. If that changes, update
; MyAppExeName here to match.
; ============================================================================

#define MyAppName "SabiPlay Music"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Omotoso Omotayo Olawande"
#define MyAppExeName "sabiplay_music.exe"
#define ReleaseDir "..\build\windows\x64\runner\Release"

[Setup]
; Keep this AppId stable across versions so upgrades replace the old install.
AppId={{8F3A2C41-6B7D-4E9A-A1C5-5D2E7F0B9A34}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=Output
OutputBaseFilename=SabiPlayMusic-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Per-user install by default avoids needing admin rights; the wizard can
; still be run elevated for an all-users install.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; Everything Flutter produced: exe, DLLs and the data\ folder.
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
