#define AppName "Dayfold"
#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef PayloadDir
  #define PayloadDir "..\\..\\dist\\windows-payload"
#endif
#ifndef RedistPath
  #define RedistPath "..\\..\\dist\\vc_redist.x64.exe"
#endif
#define AppExeName "dayfold.exe"

[Setup]
AppId={{8F2C0FC0-6C37-4E32-8B94-5F6DBA0D4E31}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Dayfold
DefaultDirName={autopf}\\Dayfold
DefaultGroupName=Dayfold
OutputBaseFilename=Dayfold-Setup-{#AppVersion}
UninstallDisplayIcon={app}\\{#AppExeName}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "{#PayloadDir}\\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#RedistPath}"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Icons]
Name: "{autoprograms}\\Dayfold"; Filename: "{app}\\{#AppExeName}"; WorkingDir: "{app}"
Name: "{autodesktop}\\Dayfold"; Filename: "{app}\\{#AppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Run]
Filename: "{tmp}\\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft Visual C++ Runtime..."; Flags: runhidden waituntilterminated; Check: not IsVCRedistInstalled
Filename: "{app}\\{#AppExeName}"; Description: "Launch Dayfold"; WorkingDir: "{app}"; Flags: postinstall nowait skipifsilent

[Code]
function IsVCRedistInstalled: Boolean;
var
  Installed: Cardinal;
begin
  Result :=
    RegQueryDWordValue(
      HKLM64,
      'SOFTWARE\\Microsoft\\VisualStudio\\14.0\\VC\\Runtimes\\x64',
      'Installed',
      Installed
    ) and (Installed = 1);
end;
