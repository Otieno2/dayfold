Unicode True
!include "MUI2.nsh"
!include "LogicLib.nsh"

!ifndef APP_VERSION
  !define APP_VERSION "0.1.0"
!endif
!ifndef PAYLOAD_DIR
  !define PAYLOAD_DIR "..\..\dist\windows-payload"
!endif
!ifndef REDIST_PATH
  !define REDIST_PATH "..\..\dist\vc_redist.x64.exe"
!endif
!ifndef OUTPUT_FILE
  !define OUTPUT_FILE "..\..\dist\Dayfold-Setup-${APP_VERSION}.exe"
!endif

Name "Dayfold"
OutFile "${OUTPUT_FILE}"
InstallDir "$PROGRAMFILES64\Dayfold"
InstallDirRegKey HKLM "Software\Dayfold" "InstallDir"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
ShowInstDetails show
ShowUninstDetails show
BrandingText "Dayfold"

VIProductVersion "${APP_VERSION}.0"
VIAddVersionKey "ProductName" "Dayfold"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "FileDescription" "Dayfold personal journal installer"
VIAddVersionKey "FileVersion" "${APP_VERSION}"
VIAddVersionKey "LegalCopyright" "Dayfold"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "Install Dayfold" SEC_INSTALL
  SetOutPath "$INSTDIR"
  File /r "${PAYLOAD_DIR}\*"

  ; Install the official Microsoft Visual C++ runtime only when missing.
  SetRegView 64
  ClearErrors
  ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64" "Installed"
  ${If} ${Errors}
    StrCpy $0 0
  ${EndIf}
  ${If} $0 != 1
    SetOutPath "$TEMP"
    File /oname=vc_redist.x64.exe "${REDIST_PATH}"
    ExecWait '"$TEMP\vc_redist.x64.exe" /install /quiet /norestart' $1
    ${If} $1 != 0
      ${If} $1 != 3010
        MessageBox MB_ICONSTOP "The Microsoft Visual C++ runtime installation failed (exit code $1). Dayfold was not installed completely."
        Abort
      ${EndIf}
      SetRebootFlag true
    ${EndIf}
    Delete "$TEMP\vc_redist.x64.exe"
  ${EndIf}

  CreateDirectory "$SMPROGRAMS\Dayfold"
  CreateShortcut "$SMPROGRAMS\Dayfold\Dayfold.lnk" "$INSTDIR\dayfold.exe" "" "$INSTDIR\dayfold.exe" 0
  CreateShortcut "$DESKTOP\Dayfold.lnk" "$INSTDIR\dayfold.exe" "" "$INSTDIR\dayfold.exe" 0

  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKLM "Software\Dayfold" "InstallDir" "$INSTDIR"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dayfold" "DisplayName" "Dayfold"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dayfold" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dayfold" "Publisher" "Dayfold"
  WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dayfold" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\Dayfold.lnk"
  Delete "$SMPROGRAMS\Dayfold\Dayfold.lnk"
  RMDir "$SMPROGRAMS\Dayfold"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dayfold"
  DeleteRegKey HKLM "Software\Dayfold"
SectionEnd
