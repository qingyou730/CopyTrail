!ifndef APP_VERSION
!define APP_VERSION "1.0.0"
!endif

!ifndef APP_ARCH
!define APP_ARCH "win-x64"
!endif

!ifndef PUBLISH_DIR
!define PUBLISH_DIR "..\dist\win-x64"
!endif

!ifndef OUTPUT_DIR
!define OUTPUT_DIR "..\dist\installer"
!endif

Unicode true
Name "CopyTrail"
Caption "CopyTrail Setup"
OutFile "${OUTPUT_DIR}\CopyTrail-Setup-${APP_VERSION}-${APP_ARCH}.exe"
InstallDir "$LOCALAPPDATA\Programs\CopyTrail"
InstallDirRegKey HKCU "Software\CopyTrail" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma

Icon "..\Assets\AppIcon.ico"
UninstallIcon "..\Assets\AppIcon.ico"

VIProductVersion "1.0.0.0"
VIAddVersionKey "ProductName" "CopyTrail"
VIAddVersionKey "CompanyName" "CopyTrail"
VIAddVersionKey "FileDescription" "CopyTrail Installer"
VIAddVersionKey "FileVersion" "${APP_VERSION}"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "LegalCopyright" "Copyright CopyTrail"

Page directory
Page instfiles

UninstPage uninstConfirm
UninstPage instfiles

Section "Install CopyTrail" SecInstall
  SetOutPath "$INSTDIR"
  File /r "${PUBLISH_DIR}\*.*"

  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "Software\CopyTrail" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "DisplayName" "CopyTrail"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "Publisher" "CopyTrail"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "DisplayIcon" "$INSTDIR\CopyTrail.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "UninstallString" "$INSTDIR\Uninstall.exe"
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail" "NoRepair" 1

  CreateDirectory "$SMPROGRAMS\CopyTrail"
  CreateShortcut "$SMPROGRAMS\CopyTrail\CopyTrail.lnk" "$INSTDIR\CopyTrail.exe" "" "$INSTDIR\CopyTrail.exe" 0
  CreateShortcut "$DESKTOP\CopyTrail.lnk" "$INSTDIR\CopyTrail.exe" "" "$INSTDIR\CopyTrail.exe" 0
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\CopyTrail.lnk"
  Delete "$SMPROGRAMS\CopyTrail\CopyTrail.lnk"
  RMDir "$SMPROGRAMS\CopyTrail"

  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\CopyTrail"
  DeleteRegKey HKCU "Software\CopyTrail"

  Delete "$INSTDIR\Uninstall.exe"
  RMDir /r "$INSTDIR"
SectionEnd
