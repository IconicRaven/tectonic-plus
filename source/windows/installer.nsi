; Pokemon Tectonic+ installer for Windows.
; Downloads the official Pokemon Tectonic 3.4.2, adds Tectonic+ to it (its files are inside
; this installer), and makes shortcuts. Built with NSIS: makensis installer.nsi

Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"

!define TITLE "Pokemon Tectonic+"
!ifndef VERSION
  !define VERSION "1.0"
!endif
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\PokemonTectonicPlus"

Name "${TITLE}"
OutFile "Tectonic+ Setup.exe"
InstallDir "$LOCALAPPDATA\Pokemon Tectonic+"
InstallDirRegKey HKCU "${UNINSTALL_KEY}" "InstallLocation"
RequestExecutionLevel user          ; The game keeps its saves in its own folder, so it goes where you can write
SetCompressor /SOLID lzma
BrandingText "Tectonic+ ${VERSION}, an unofficial fan version of Pokemon Tectonic"
VIProductVersion "${VERSION}.0.0"
VIAddVersionKey "ProductName" "${TITLE}"
VIAddVersionKey "FileDescription" "${TITLE} installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "CC BY-NC-SA 4.0. Not made or supported by the Tectonic team."

!define MUI_ICON "icon.ico"
!define MUI_UNICON "icon.ico"
!define MUI_WELCOMEPAGE_TITLE "Pokemon Tectonic+ ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "An unofficial fan version of Pokemon Tectonic 3.4.2, by IconicRaven. Not made or supported by the Tectonic team.$\r$\n$\r$\nThis downloads the official Pokemon Tectonic 3.4.2 from the Tectonic team's own link (about 1 GB), then adds Tectonic+ to it.$\r$\n$\r$\nIf you already have Tectonic+ here, this updates it and keeps your saves."
!define MUI_FINISHPAGE_RUN "$INSTDIR\Game.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Play Pokemon Tectonic+"
!define MUI_ABORTWARNING

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "Install"
  SetOutPath "$INSTDIR"
  CreateDirectory "$INSTDIR"

  DetailPrint "Getting Pokemon Tectonic 3.4.2..."
  InitPluginsDir
  File "/oname=$PLUGINSDIR\getgame.ps1" "getgame.ps1"
  ; A zip of the game already in Downloads is used instead of downloading it again
  nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PLUGINSDIR\getgame.ps1" -Dest "$INSTDIR"'
  Pop $0
  ${If} $0 == "2"
    MessageBox MB_ICONINFORMATION "The automatic download didn't work (Google Drive sometimes limits busy files).$\r$\n$\r$\nThe official download page is open in your browser. Download Pokemon Tectonic 3.4.2 there, leave the zip in Downloads, and run this installer again. It will use that file." /SD IDOK
    Abort "Not installed: the game couldn't be downloaded."
  ${ElseIf} $0 != "0"
    MessageBox MB_ICONSTOP "Pokemon Tectonic couldn't be set up. The details are in the list above.$\r$\n$\r$\nRun the installer again to retry." /SD IDOK
    Abort "Not installed."
  ${EndIf}

  DetailPrint "Adding Tectonic+ ${VERSION}..."
  SetOverwrite on
  File /r "files\*.*"
  ; Its letters go in the game's own Fonts folder
  CopyFiles /SILENT "$INSTDIR\Plugins\Tectonic Plus\Fonts\*.ttf" "$INSTDIR\Fonts"

  CreateShortcut "$DESKTOP\Pokemon Tectonic+.lnk" "$INSTDIR\Game.exe" "" "$INSTDIR\Game.exe" 0
  CreateDirectory "$SMPROGRAMS\Pokemon Tectonic+"
  CreateShortcut "$SMPROGRAMS\Pokemon Tectonic+\Pokemon Tectonic+.lnk" "$INSTDIR\Game.exe" "" "$INSTDIR\Game.exe" 0
  CreateShortcut "$SMPROGRAMS\Pokemon Tectonic+\Uninstall Tectonic+.lnk" "$INSTDIR\Uninstall Tectonic+.exe"

  WriteUninstaller "$INSTDIR\Uninstall Tectonic+.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "${TITLE}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "Publisher" "IconicRaven"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\Game.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\Uninstall Tectonic+.exe"'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
SectionEnd

; Everything goes but the saves, unless you say they can go too
Section "Uninstall"
  Delete "$DESKTOP\Pokemon Tectonic+.lnk"
  RMDir /r "$SMPROGRAMS\Pokemon Tectonic+"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  ${If} ${FileExists} "$INSTDIR\Save Game\*.*"
    MessageBox MB_YESNO|MB_ICONQUESTION "Delete your saves too?$\r$\n$\r$\nNo keeps the Save Game folder in $INSTDIR." /SD IDNO IDYES wipe
    Rename "$INSTDIR\Save Game" "$TEMP\Tectonic Plus Saves"
    RMDir /r "$INSTDIR"
    CreateDirectory "$INSTDIR"
    Rename "$TEMP\Tectonic Plus Saves" "$INSTDIR\Save Game"
    Goto done
  ${EndIf}
  wipe:
  RMDir /r "$INSTDIR"
  done:
SectionEnd
