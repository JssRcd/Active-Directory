# ==========================================
# MODULO 4: GPO, CIERRE FORZADO Y APPLOCKER
# ==========================================
Write-Host "`n[*] MODULO 4: Desplegando Directivas de Seguridad..." -ForegroundColor Cyan

Import-Module ActiveDirectory
Import-Module GroupPolicy

$GpoName = "GPO_Seguridad_Entorno"
$domDN   = (Get-ADDomain).DistinguishedName
$domFQDN = (Get-ADDomain).DNSRoot

# ------------------------------------------------------------------
# 1. CREAR GPO Y VINCULARLA AL DOMINIO
# ------------------------------------------------------------------
if (-not (Get-GPO -Name $GpoName -ErrorAction SilentlyContinue)) {
    New-GPO -Name $GpoName | Out-Null
    New-GPLink -Name $GpoName -Target $domDN | Out-Null
    Write-Host "  [+] GPO '$GpoName' creada y vinculada." -ForegroundColor Green
} else {
    Write-Host "  [=] GPO '$GpoName' ya existe." -ForegroundColor DarkGray
}

$Gpo = Get-GPO -Name $GpoName

# ------------------------------------------------------------------
# 2. CIERRE DE SESION FORZADO AL EXPIRAR HORARIO
# ------------------------------------------------------------------
Set-GPRegistryValue -Name $GpoName `
    -Key "HKLM\System\CurrentControlSet\Control\Lsa" `
    -ValueName "ForceLogoffWhenHourExpire" -Type DWord -Value 1 | Out-Null
Write-Host "  [+] Force Logoff inyectado (LSA)." -ForegroundColor Green

# ------------------------------------------------------------------
# 3. ACTIVAR AppIDSvc EN CLIENTES VIA GPO
# ------------------------------------------------------------------
Set-GPRegistryValue -Name $GpoName `
    -Key "HKLM\System\CurrentControlSet\Services\AppIDSvc" `
    -ValueName "Start" -Type DWord -Value 2 | Out-Null
Write-Host "  [+] AppIDSvc configurado en Automatico via GPO." -ForegroundColor Green

# ------------------------------------------------------------------
# 4. SID DEL GRUPO No_Cuates
# ------------------------------------------------------------------
$SidNoCuates = (Get-ADGroup -Identity "Grupo_No_Cuates" -ErrorAction Stop).SID.Value
Write-Host "  [+] SID Grupo_No_Cuates: $SidNoCuates" -ForegroundColor DarkGray

# ------------------------------------------------------------------
# 5. HASHES CONFIRMADOS DEL CLIENTE Win10 Education (19041.5794)
#
#    Barrido en cliente encontro tres binarios distintos:
#    - DA5807BB (200704): System32\notepad.exe y WinSxS (x64)
#    - 87F53BC4 (165888): SysWOW64\notepad.exe (x86/32-bit)
#    - 5F583497 (225280): notepad.exe del servidor WS2022
# ------------------------------------------------------------------
$hashWin10_x64 = "0xDA5807BB0997CC6B5132950EC87EDA2B33B1AC4533CF1F7A22A6F3B576ED7C5B"
$lenWin10_x64  = 200704

$hashWin10_x86 = "0x87F53BC444C05230CE439DBB127C03F2E374067D6FB08E91C834371FD9ECF661"
$lenWin10_x86  = 165888

$notepadServidor = "$env:SystemRoot\System32\notepad.exe"
$infoServidor    = Get-AppLockerFileInformation -Path $notepadServidor
$hashServidor    = $infoServidor.Hash.HashDataString
$lenServidor     = (Get-Item $notepadServidor).Length

Write-Host "  [+] Hash Win10 x64 : $($hashWin10_x64.Substring(0,20))... ($lenWin10_x64 bytes)" -ForegroundColor DarkGray
Write-Host "  [+] Hash Win10 x86 : $($hashWin10_x86.Substring(0,20))... ($lenWin10_x86 bytes)" -ForegroundColor DarkGray
Write-Host "  [+] Hash WS2022    : $($hashServidor.Substring(0,20))... ($lenServidor bytes)" -ForegroundColor DarkGray

# ------------------------------------------------------------------
# 6. GUIDs UNICOS POR EJECUCION
# ------------------------------------------------------------------
$gAdmins    = [System.Guid]::NewGuid().ToString()
$gWindir    = [System.Guid]::NewGuid().ToString()
$gProgfiles = [System.Guid]::NewGuid().ToString()
$gDenyRuta  = [System.Guid]::NewGuid().ToString()
$gDenyHash  = [System.Guid]::NewGuid().ToString()
$gAppx      = [System.Guid]::NewGuid().ToString()

# ------------------------------------------------------------------
# 7. CONSTRUIR XML DE APPLOCKER
# ------------------------------------------------------------------
$AppLockerXml = @"
<AppLockerPolicy Version="1">
  <RuleCollection Type="Exe" EnforcementMode="Enabled">

    <FilePathRule Id="$gAdmins"
                  Name="Permitir Administradores"
                  Description="Administradores sin restricciones"
                  UserOrGroupSid="S-1-5-32-544" Action="Allow">
      <Conditions><FilePathCondition Path="*" /></Conditions>
    </FilePathRule>

    <FilePathRule Id="$gWindir"
                  Name="Permitir WINDIR a todos"
                  Description="Regla base obligatoria"
                  UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions><FilePathCondition Path="%WINDIR%\*" /></Conditions>
    </FilePathRule>

    <FilePathRule Id="$gProgfiles"
                  Name="Permitir PROGRAMFILES a todos"
                  Description="Regla base obligatoria"
                  UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions><FilePathCondition Path="%PROGRAMFILES%\*" /></Conditions>
    </FilePathRule>

    <FilePathRule Id="$gDenyRuta"
                  Name="Bloquear notepad por ruta - No_Cuates"
                  Description="Bloquea notepad en System32"
                  UserOrGroupSid="$SidNoCuates" Action="Deny">
      <Conditions><FilePathCondition Path="%WINDIR%\System32\notepad.exe" /></Conditions>
    </FilePathRule>

    <FileHashRule Id="$gDenyHash"
                  Name="Bloquear notepad por hash - No_Cuates"
                  Description="Cubre x64 Win10, x86 Win10 y WS2022"
                  UserOrGroupSid="$SidNoCuates" Action="Deny">
      <Conditions>
        <FileHashCondition>
          <FileHash Type="SHA256"
                    Data="$hashWin10_x64"
                    SourceFileName="notepad.exe"
                    SourceFileLength="$lenWin10_x64" />
          <FileHash Type="SHA256"
                    Data="$hashWin10_x86"
                    SourceFileName="notepad.exe"
                    SourceFileLength="$lenWin10_x86" />
          <FileHash Type="SHA256"
                    Data="$hashServidor"
                    SourceFileName="notepad.exe"
                    SourceFileLength="$lenServidor" />
        </FileHashCondition>
      </Conditions>
    </FileHashRule>

  </RuleCollection>

  <RuleCollection Type="Appx" EnforcementMode="Enabled">
    <FilePublisherRule Id="$gAppx"
                       Name="Permitir todas las apps empaquetadas"
                       Description="Obligatoria en Win10 para no romper apps del sistema"
                       UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions>
        <FilePublisherCondition PublisherName="*" ProductName="*" BinaryName="*">
          <BinaryVersionRange LowSection="0.0.0.0" HighSection="*" />
        </FilePublisherCondition>
      </Conditions>
    </FilePublisherRule>
  </RuleCollection>

</AppLockerPolicy>
"@

# ------------------------------------------------------------------
# 8. ESCRIBIR XML DIRECTAMENTE EN SYSVOL
#
#    Set-AppLockerPolicy -Ldap no escribe en SYSVOL en este entorno.
#    La unica forma confiable es crear la carpeta y los archivos XML
#    directamente en la ruta de la GPO dentro de SYSVOL.
#
#    AppLocker espera un archivo por tipo de regla con nombre exacto:
#      Exe       -> EXE AND DLL Rules
#      Appx      -> PACKAGED APP RULES
#      Script    -> Script Rules (no usado, pero puede requerirse)
#      Msi       -> Windows Installer Rules (no usado)
# ------------------------------------------------------------------
$SysvolAppLocker = "\\$domFQDN\SYSVOL\$domFQDN\Policies\{$($Gpo.Id)}\Machine\Microsoft\Windows NT\AppLocker"

if (-not (Test-Path $SysvolAppLocker)) {
    New-Item -Path $SysvolAppLocker -ItemType Directory -Force | Out-Null
    Write-Host "  [+] Carpeta AppLocker creada en SYSVOL." -ForegroundColor Green
}

# Guardar el XML completo en C:\Temp para referencia
$xmlPath = "C:\Temp\AppLockerFinal.xml"
$AppLockerXml | Out-File -FilePath $xmlPath -Encoding UTF8 -Force

# AppLocker en SYSVOL espera los bloques separados por tipo en archivos individuales
# Extraer solo el bloque Exe y escribirlo
$xmlExe = @"
<AppLockerPolicy Version="1">
  <RuleCollection Type="Exe" EnforcementMode="Enabled">

    <FilePathRule Id="$gAdmins"
                  Name="Permitir Administradores"
                  Description="Administradores sin restricciones"
                  UserOrGroupSid="S-1-5-32-544" Action="Allow">
      <Conditions><FilePathCondition Path="*" /></Conditions>
    </FilePathRule>

    <FilePathRule Id="$gWindir"
                  Name="Permitir WINDIR a todos"
                  Description="Regla base obligatoria"
                  UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions><FilePathCondition Path="%WINDIR%\*" /></Conditions>
    </FilePathRule>

    <FilePathRule Id="$gProgfiles"
                  Name="Permitir PROGRAMFILES a todos"
                  Description="Regla base obligatoria"
                  UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions><FilePathCondition Path="%PROGRAMFILES%\*" /></Conditions>
    </FilePathRule>

    <FilePathRule Id="$gDenyRuta"
                  Name="Bloquear notepad por ruta - No_Cuates"
                  Description="Bloquea notepad en System32"
                  UserOrGroupSid="$SidNoCuates" Action="Deny">
      <Conditions><FilePathCondition Path="%WINDIR%\System32\notepad.exe" /></Conditions>
    </FilePathRule>

    <FileHashRule Id="$gDenyHash"
                  Name="Bloquear notepad por hash - No_Cuates"
                  Description="Cubre x64 Win10, x86 Win10 y WS2022"
                  UserOrGroupSid="$SidNoCuates" Action="Deny">
      <Conditions>
        <FileHashCondition>
          <FileHash Type="SHA256"
                    Data="$hashWin10_x64"
                    SourceFileName="notepad.exe"
                    SourceFileLength="$lenWin10_x64" />
          <FileHash Type="SHA256"
                    Data="$hashWin10_x86"
                    SourceFileName="notepad.exe"
                    SourceFileLength="$lenWin10_x86" />
          <FileHash Type="SHA256"
                    Data="$hashServidor"
                    SourceFileName="notepad.exe"
                    SourceFileLength="$lenServidor" />
        </FileHashCondition>
      </Conditions>
    </FileHashRule>

  </RuleCollection>
</AppLockerPolicy>
"@

$xmlAppx = @"
<AppLockerPolicy Version="1">
  <RuleCollection Type="Appx" EnforcementMode="Enabled">
    <FilePublisherRule Id="$gAppx"
                       Name="Permitir todas las apps empaquetadas"
                       Description="Obligatoria en Win10"
                       UserOrGroupSid="S-1-1-0" Action="Allow">
      <Conditions>
        <FilePublisherCondition PublisherName="*" ProductName="*" BinaryName="*">
          <BinaryVersionRange LowSection="0.0.0.0" HighSection="*" />
        </FilePublisherCondition>
      </Conditions>
    </FilePublisherRule>
  </RuleCollection>
</AppLockerPolicy>
"@

# Escribir archivos en SYSVOL con los nombres exactos que AppLocker espera
$xmlExe  | Out-File -FilePath "$SysvolAppLocker\Exe"  -Encoding Unicode -Force
$xmlAppx | Out-File -FilePath "$SysvolAppLocker\Appx" -Encoding Unicode -Force

Write-Host "  [+] Reglas escritas en SYSVOL:" -ForegroundColor Green
Write-Host "      $SysvolAppLocker\Exe" -ForegroundColor DarkGray
Write-Host "      $SysvolAppLocker\Appx" -ForegroundColor DarkGray

# Verificar que los archivos quedaron escritos
if ((Test-Path "$SysvolAppLocker\Exe") -and (Test-Path "$SysvolAppLocker\Appx")) {
    Write-Host "  [+] Verificacion OK: ambos archivos existen en SYSVOL." -ForegroundColor Green
} else {
    Write-Host "  [-] ERROR: Alguno de los archivos no se escribio correctamente." -ForegroundColor Red
}

# ------------------------------------------------------------------
# 9. ACTIVAR AppIDSvc LOCALMENTE EN EL SERVIDOR
# ------------------------------------------------------------------
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Services\AppIDSvc" -Name "Start" -Value 2 -ErrorAction SilentlyContinue
Start-Service AppIDSvc -ErrorAction SilentlyContinue
Write-Host "  [+] AppIDSvc activo en servidor." -ForegroundColor Green
Write-Host "  [+] Modulo completado." -ForegroundColor Green
Write-Host ""
Write-Host "  SIGUIENTE PASO en el cliente (como Administrador):" -ForegroundColor Yellow
Write-Host "    gpupdate /force" -ForegroundColor White
Write-Host "    Get-AppLockerPolicy -Effective | Select -ExpandProperty RuleCollections | Select Name, Action" -ForegroundColor White