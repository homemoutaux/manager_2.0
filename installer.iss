; ===============================
; Inno Setup script pour Flutter
; ===============================

#define MyAppName "test_clean_project"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "VotreNomOuSociété"
#define MyAppURL "https://example.com"
#define MyAppExeName "test_clean_project.exe"   ; <-- nom exact de l'exe
#define MyAppId "{{A2B9B5F8-7D4E-4D8F-9D6F-8A1E4C2B7A31}}"  ; GUID arbitraire

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={pf}\{#MyAppName}
DefaultGroupName={#MyAppName}
OutputBaseFilename={#MyAppName}-Setup-{#MyAppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\{#MyAppExeName}
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
SetupLogging=yes
; Optionnel : utiliser l'icône de votre app
; SetupIconFile=windows\runner\resources\app_icon.ico

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "Créer un raccourci sur le Bureau"; GroupDescription: "Raccourcis :"; Flags: unchecked

[Files]
; Copie TOUT le contenu du build release Flutter
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{commondesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Lancer {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Exemple si vous créez un dossier temp dans {app}
Type: filesandordirs; Name: "{app}\temp"
