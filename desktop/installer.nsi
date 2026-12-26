; Instalador do DeskWeb para Windows, por usuário: não pede administrador.
; Quem chama é scripts/build-desktop.sh, com VERSION, SOURCE (pasta pronta) e OUTPUT.
Unicode true
SetCompressor /SOLID lzma
ManifestDPIAware true
RequestExecutionLevel user

!include MUI2.nsh
!include LogicLib.nsh
!include WinVer.nsh
!include FileFunc.nsh
!include x64.nsh

!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\DeskWeb"
!define RUN_KEY "Software\Microsoft\Windows\CurrentVersion\Run"
!define WEBVIEW_KEY "Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}"
; Pasta de dados: o `identifier` de tauri.conf.json.
!define DATA "app.deskweb.desktop"

Name "DeskWeb"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\DeskWeb"
InstallDirRegKey HKCU "${UNINSTALL_KEY}" "InstallLocation"

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "DeskWeb"
VIAddVersionKey "FileDescription" "DeskWeb"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "Fernando Wahl"

!define MUI_ICON "icons\icon.ico"
!define MUI_UNICON "icons\icon.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "icons\instalador.bmp"
!define MUI_FINISHPAGE_RUN "$INSTDIR\deskweb.exe"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

; Sem tradução para o idioma do sistema, vale o primeiro.
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "PortugueseBR"
!insertmacro MUI_LANGUAGE "Portuguese"
!insertmacro MUI_LANGUAGE "Spanish"
!insertmacro MUI_LANGUAGE "SpanishInternational"

!macro TEXT name en pt es
  LangString ${name} ${LANG_ENGLISH} "${en}"
  LangString ${name} ${LANG_PORTUGUESEBR} "${pt}"
  LangString ${name} ${LANG_PORTUGUESE} "${pt}"
  LangString ${name} ${LANG_SPANISH} "${es}"
  LangString ${name} ${LANG_SPANISHINTERNATIONAL} "${es}"
!macroend
!insertmacro TEXT NeedsWindows11 "DeskWeb needs 64-bit Windows 11." "O DeskWeb precisa do Windows 11 de 64 bits." "DeskWeb necesita Windows 11 de 64 bits."
!insertmacro TEXT NeedsWebView "DeskWeb needs Microsoft Edge WebView2 Runtime, which was not found. Install it from Microsoft's website and run this installer again." "O DeskWeb precisa do Microsoft Edge WebView2 Runtime, que não foi encontrado. Instale pelo site da Microsoft e abra este instalador de novo." "DeskWeb necesita Microsoft Edge WebView2 Runtime, que no se encontró. Instálalo desde el sitio de Microsoft y vuelve a abrir este instalador."
!insertmacro TEXT StillOpen "DeskWeb is still open. Quit it from the icon near the clock and try again." "O DeskWeb ainda está aberto. Saia pelo ícone perto do relógio e tente de novo." "DeskWeb sigue abierto. Ciérralo desde el icono junto al reloj e inténtalo de nuevo."
!insertmacro TEXT DeleteData "Also delete your DeskWeb settings?" "Apagar também os seus ajustes do DeskWeb?" "¿Borrar también tus ajustes de DeskWeb?"

!insertmacro TEXT BackupFile "DeskWeb backup" "Backup do DeskWeb" "Copia de DeskWeb"
!insertmacro TEXT ThemeFile "DeskWeb theme" "Tema do DeskWeb" "Tema de DeskWeb"

; Avisa o Explorador que os tipos de arquivo mudaram.
!macro REFRESH_ICONS
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'
!macroend

; Fecha a cópia desta pasta e espera o Windows soltar o arquivo.
!macro CLOSE_APP
  ${If} ${FileExists} "$INSTDIR\deskweb.exe"
    nsExec::Exec 'taskkill /F /IM deskweb.exe'
    Pop $0
    StrCpy $1 0
    ${Do}
      ClearErrors
      Delete "$INSTDIR\deskweb.exe"
      ${IfNot} ${Errors}
        ${ExitDo}
      ${EndIf}
      IntOp $1 $1 + 1
      ${If} $1 > 20
        MessageBox MB_OK|MB_ICONSTOP "$(StillOpen)" /SD IDOK
        SetErrorLevel 2
        Abort "$(StillOpen)"
      ${EndIf}
      Sleep 250
    ${Loop}
    ; O app foi fechado à força: redesenha o papel de parede do Windows, sem mudar o que está gravado.
    System::Call 'user32::SystemParametersInfoW(i 0x73, i ${NSIS_MAX_STRLEN}, w .r0, i 0) i .r1'
    ${If} $1 <> 0
      System::Call 'user32::SystemParametersInfoW(i 0x14, i 0, w r0, i 0)'
    ${EndIf}
  ${EndIf}
!macroend

Function .onInit
  ${IfNot} ${RunningX64}
  ${OrIfNot} ${AtLeastBuild} 22000
    MessageBox MB_OK|MB_ICONSTOP "$(NeedsWindows11)" /SD IDOK
    SetErrorLevel 3
    Abort
  ${EndIf}
  ; Vem com o Windows 11, mas há instalações que o removem.
  ReadRegStr $0 HKLM "Software\WOW6432Node\${WEBVIEW_KEY}" "pv"
  ${If} $0 == ""
    ReadRegStr $0 HKCU "Software\${WEBVIEW_KEY}" "pv"
  ${EndIf}
  ${If} $0 == ""
  ${OrIf} $0 == "0.0.0.0"
    MessageBox MB_OK|MB_ICONSTOP "$(NeedsWebView)" /SD IDOK
    SetErrorLevel 4
    Abort
  ${EndIf}
FunctionEnd

; O app se atualiza com `/S /REABRIR`: volta a abrir no fim, também se a instalação não deu certo.
!macro REOPEN
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/REABRIR" $1
  ${IfNot} ${Errors}
  ${AndIf} ${FileExists} "$INSTDIR\deskweb.exe"
    Exec '"$INSTDIR\deskweb.exe"'
  ${EndIf}
!macroend

Function .onInstSuccess
  !insertmacro REOPEN
FunctionEnd

Function .onInstFailed
  !insertmacro REOPEN
FunctionEnd

Section
  !insertmacro CLOSE_APP
  SetOutPath "$INSTDIR"
  File "${SOURCE}/deskweb.exe"
  File "${SOURCE}/deskweb-hook.exe"
  File "${SOURCE}/WebView2Loader.dll"
  File "../LICENSE.md"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortcut "$SMPROGRAMS\DeskWeb.lnk" "$INSTDIR\deskweb.exe"

  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "DeskWeb"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\deskweb.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "Publisher" "Fernando Wahl"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "URLInfoAbout" "https://github.com/FernandoWahl/deskweb"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL_KEY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
  ; Backup do DeskWeb: abre com dois cliques.
  WriteRegStr HKCU "Software\Classes\.deskwebbackup" "" "DeskWeb.Backup"
  WriteRegStr HKCU "Software\Classes\DeskWeb.Backup" "" "$(BackupFile)"
  WriteRegStr HKCU "Software\Classes\DeskWeb.Backup\DefaultIcon" "" "$INSTDIR\deskweb.exe,0"
  WriteRegStr HKCU "Software\Classes\DeskWeb.Backup\shell\open\command" "" '"$INSTDIR\deskweb.exe" "%1"'
  ; Tema do DeskWeb: abre com dois cliques.
  WriteRegStr HKCU "Software\Classes\.deskwebtheme" "" "DeskWeb.Theme"
  WriteRegStr HKCU "Software\Classes\DeskWeb.Theme" "" "$(ThemeFile)"
  WriteRegStr HKCU "Software\Classes\DeskWeb.Theme\DefaultIcon" "" "$INSTDIR\deskweb.exe,0"
  WriteRegStr HKCU "Software\Classes\DeskWeb.Theme\shell\open\command" "" '"$INSTDIR\deskweb.exe" "%1"'
  !insertmacro REFRESH_ICONS
  SectionGetSize 0 $0
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "EstimatedSize" $0
SectionEnd

Section Uninstall
  !insertmacro CLOSE_APP
  ; Só o que o instalador pôs: a pasta pode ter sido escolhida pela pessoa e ter outras coisas.
  ; Tira os avisos que o DeskWeb pôs no Claude Code, Codex, Cursor e Antigravity: eles chamariam um programa que não existe mais.
  nsExec::Exec '"$INSTDIR\deskweb-hook.exe" --uninstall'
  Pop $0
  Delete "$INSTDIR\deskweb-hook.exe"
  Delete "$INSTDIR\WebView2Loader.dll"
  Delete "$INSTDIR\LICENSE.md"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\DeskWeb.lnk"

  ReadRegStr $0 HKCU "${RUN_KEY}" "DeskWeb"
  ${If} $0 == '"$INSTDIR\deskweb.exe"'
    DeleteRegValue HKCU "${RUN_KEY}" "DeskWeb"
  ${EndIf}
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  DeleteRegKey HKCU "Software\Classes\.deskwebbackup"
  DeleteRegKey HKCU "Software\Classes\DeskWeb.Backup"
  DeleteRegKey HKCU "Software\Classes\.deskwebtheme"
  DeleteRegKey HKCU "Software\Classes\DeskWeb.Theme"
  !insertmacro REFRESH_ICONS

  ; Sem perguntar (/S), os ajustes ficam.
  ${If} ${Cmd} `MessageBox MB_YESNO|MB_ICONQUESTION|MB_DEFBUTTON2 "$(DeleteData)" /SD IDNO IDYES`
    RMDir /r "$APPDATA\${DATA}"
    RMDir /r "$LOCALAPPDATA\${DATA}"
  ${EndIf}
SectionEnd
