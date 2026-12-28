; Per-user installer. Build: ISCC /DVersion=x.y.z tools\windows.iss
[Setup]
AppId=pl.miedza.miedza
AppName=Miedza
AppVersion={#Version}
DefaultDirName={localappdata}\Programs\Miedza
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
CloseApplications=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\miedza.exe
OutputDir=..\dist
OutputBaseFilename=miedza-{#Version}-windows-setup

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Miedza"; Filename: "{app}\miedza.exe"
Name: "{autodesktop}\Miedza"; Filename: "{app}\miedza.exe"

[Run]
Filename: "{app}\miedza.exe"; Description: "Miedza"; Flags: nowait postinstall skipifsilent
Filename: "{app}\miedza.exe"; Flags: nowait skipifnotsilent
