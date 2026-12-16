#ifndef AppVersion
  #define AppVersion "0.8.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\release-assets"
#endif
#ifndef OutputBaseFilename
  #define OutputBaseFilename "PomoFlux-Windows-x64-Setup"
#endif

[Setup]
AppId={{B7A4E5D1-4F3A-4C9E-9A21-6E8F2C109D4B}}
AppName=PomoFlux
AppVersion={#AppVersion}
AppPublisher=Summerburier
AppPublisherURL=https://github.com/Summerburier/PomoFlux
AppSupportURL=https://github.com/Summerburier/PomoFlux/issues
DefaultDirName={autopf}\PomoFlux
DefaultGroupName=PomoFlux
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\..\assets\app.ico
UninstallDisplayIcon={app}\pomoflux.exe
CloseApplications=yes
RestartApplications=no
OutputDir={#OutputDir}
OutputBaseFilename={#OutputBaseFilename}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\PomoFlux"; Filename: "{app}\pomoflux.exe"
Name: "{autodesktop}\PomoFlux"; Filename: "{app}\pomoflux.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pomoflux.exe"; Description: "{cm:LaunchProgram,PomoFlux}"; Flags: nowait postinstall skipifsilent
