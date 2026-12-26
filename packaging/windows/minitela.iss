#define MyAppName "Minitela"
#define MyAppVersion "1.3.0"
#define MyAppExeName "minitela.exe"
#define MyAppURL "https://github.com/itsrafaangelo/Minitela-Positivo-Vision-R15M"

[Setup]
AppId={{8F3C2A71-6B14-4E90-9C2A-1F7B4D8E2A11}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher=Minitela
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases/latest
VersionInfoVersion={#MyAppVersion}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoProductName={#MyAppName}
DefaultDirName={autopf}\Minitela
DefaultGroupName=Minitela
OutputDir=..\..\dist
OutputBaseFilename=Minitela-Setup
Compression=lzma
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64
WizardStyle=modern
UninstallDisplayIcon={app}\{#MyAppExeName}
CloseApplications=yes
RestartApplications=yes
UsePreviousAppDir=yes

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "desktopicon"; Description: "Criar um ícone na área de trabalho"; GroupDescription: "Atalhos:"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\build\windows\runtime\*"; DestDir: "{app}\share\minitela"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\.env.example"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Minitela"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\Minitela"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon
Name: "{group}\Atualizações da Minitela"; Filename: "{#MyAppURL}/releases/latest"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Abrir a Minitela"; Flags: nowait postinstall skipifsilent
