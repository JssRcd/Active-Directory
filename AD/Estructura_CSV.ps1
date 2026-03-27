# ==========================================
# MODULO 2: ESTRUCTURA AD Y USUARIOS (CSV)
# ==========================================
Import-Module ActiveDirectory
$ErrorActionPreference = "SilentlyContinue"

Write-Host "[*] MODULO 2: Creando OUs, Grupos y Usuarios desde CSV..." -ForegroundColor Cyan

# Validar existencia del CSV antes de continuar
$csvPath = "C:\Temp\usuarios.csv"
if (-not (Test-Path $csvPath)) {
    Write-Host "  [-] ERROR CRITICO: No se encuentra $csvPath" -ForegroundColor Red
    Write-Host "  [-] El CSV debe tener columnas: Usuario,Nombre,Apellido,Password,Departamento" -ForegroundColor Yellow
    return
}

$domain   = Get-ADDomain
$domainDN = $domain.DistinguishedName
Write-Host "  [*] Dominio detectado: $domainDN" -ForegroundColor Yellow

# ------------------------------------------------------------------
# 1. CREAR UNIDADES ORGANIZATIVAS
# ------------------------------------------------------------------
$uos = @("Cuates", "No_Cuates")
foreach ($uo in $uos) {
    $existe = Get-ADOrganizationalUnit -Filter "Name -eq '$uo'" -ErrorAction SilentlyContinue
    if (-not $existe) {
        New-ADOrganizationalUnit -Name $uo -Path $domainDN -ProtectedFromAccidentalDeletion $false | Out-Null
        Write-Host "  [+] OU creada: $uo" -ForegroundColor Green
    } else {
        Write-Host "  [=] OU ya existe: $uo" -ForegroundColor DarkGray
    }
}

# ------------------------------------------------------------------
# 2. CREAR GRUPOS DE SEGURIDAD GLOBALES
#    Son usados por AppLocker (SID dinamico) y por sssd en Linux
# ------------------------------------------------------------------
foreach ($uo in $uos) {
    $GroupName = "Grupo_$uo"
    $uoPath    = "OU=$uo,$domainDN"
    $existe    = Get-ADGroup -Filter "Name -eq '$GroupName'" -ErrorAction SilentlyContinue
    if (-not $existe) {
        New-ADGroup -Name $GroupName -GroupScope Global -GroupCategory Security -Path $uoPath | Out-Null
        Write-Host "  [+] Grupo creado: $GroupName" -ForegroundColor Green
    } else {
        Write-Host "  [=] Grupo ya existe: $GroupName" -ForegroundColor DarkGray
    }
}

# ------------------------------------------------------------------
# 3. CONVERSION DE HORARIO LOCAL A ARRAY DE 21 BYTES (UTC)
#
#    Active Directory almacena LogonHours como 21 bytes = 7 dias x 3 bytes.
#    Cada byte cubre 8 horas. Cada bit = 1 hora especifica en UTC.
#    El offset se aplica para convertir la hora local ingresada a UTC.
# ------------------------------------------------------------------
function Get-LogonHoursArray {
    param (
        [int]$StartHour,   # Hora local de inicio (0-23)
        [int]$EndHour      # Hora local de fin   (0-23, puede ser menor que Start si cruza medianoche)
    )

    [byte[]]$hoursArray = New-Object byte[] 21
    $offset = [TimeZoneInfo]::Local.GetUtcOffset([DateTime]::Now).Hours

    for ($day = 0; $day -lt 7; $day++) {
        for ($hour = 0; $hour -lt 24; $hour++) {

            # Determinar si la hora local esta dentro del rango permitido
            $hasAccess = $false
            if ($StartHour -lt $EndHour) {
                # Rango normal (ej. 8 a 15)
                $hasAccess = ($hour -ge $StartHour -and $hour -lt $EndHour)
            } else {
                # Rango que cruza medianoche (ej. 15 a 2)
                $hasAccess = ($hour -ge $StartHour -or $hour -lt $EndHour)
            }

            if ($hasAccess) {
                # Convertir hora local a UTC
                $utcHour = $hour - $offset
                $utcDay  = $day

                if ($utcHour -lt 0)  { $utcHour += 24; $utcDay = ($day - 1 + 7) % 7 }
                if ($utcHour -ge 24) { $utcHour -= 24; $utcDay = ($day + 1) % 7     }

                $byteIndex = ($utcDay * 3) + [math]::Floor($utcHour / 8)
                $bitIndex  = $utcHour % 8
                $hoursArray[$byteIndex] = $hoursArray[$byteIndex] -bor (1 -shl $bitIndex)
            }
        }
    }
    return $hoursArray
}

# Cuates:    08:00 - 15:00 local
# No_Cuates: 15:00 - 02:00 local (cruza medianoche)
$hoursCuates   = Get-LogonHoursArray -StartHour 8  -EndHour 15
$hoursNoCuates = Get-LogonHoursArray -StartHour 15 -EndHour 2

# ------------------------------------------------------------------
# 4. CREAR USUARIOS DESDE CSV
#    Columnas esperadas: Usuario, Nombre, Apellido, Password, Departamento
# ------------------------------------------------------------------
Write-Host "  [*] Procesando usuarios desde $csvPath..." -ForegroundColor Yellow
$usuarios = Import-Csv -Path $csvPath -Encoding UTF8

# Validar que el CSV tenga las columnas necesarias
$colsRequeridas = @("Usuario","Nombre","Apellido","Password","Departamento")
$colsCSV = $usuarios[0].PSObject.Properties.Name
foreach ($col in $colsRequeridas) {
    if ($col -notin $colsCSV) {
        Write-Host "  [-] ERROR: Falta la columna '$col' en el CSV." -ForegroundColor Red
        return
    }
}

foreach ($u in $usuarios) {
    # Validar que el Departamento sea uno de los dos esperados
    if ($u.Departamento -notin @("Cuates", "No_Cuates")) {
        Write-Host "  [!] Departamento invalido '$($u.Departamento)' para usuario $($u.Usuario). Saltando." -ForegroundColor Yellow
        continue
    }

    $uoPath    = "OU=$($u.Departamento),$domainDN"
    $upn       = "$($u.Usuario)@$($domain.DNSRoot)"
    $GroupName = "Grupo_$($u.Departamento)"
    $logonHours = if ($u.Departamento -eq "Cuates") { $hoursCuates } else { $hoursNoCuates }

    $existe = Get-ADUser -Filter "SamAccountName -eq '$($u.Usuario)'" -ErrorAction SilentlyContinue

    if (-not $existe) {
        $passSecure = ConvertTo-SecureString $u.Password -AsPlainText -Force

        New-ADUser `
            -SamAccountName      $u.Usuario `
            -UserPrincipalName   $upn `
            -Name                "$($u.Nombre) $($u.Apellido)" `
            -GivenName           $u.Nombre `
            -Surname             $u.Apellido `
            -Path                $uoPath `
            -AccountPassword     $passSecure `
            -Enabled             $true `
            -PasswordNeverExpires $true

        # Aplicar horario de inicio de sesion en UTC (formato 21 bytes)
        Set-ADUser -Identity $u.Usuario -Replace @{ logonhours = $logonHours }

        # Agregar al grupo de seguridad correspondiente
        Add-ADGroupMember -Identity $GroupName -Members $u.Usuario

        # Crear carpeta personal dentro de la carpeta de su grupo
        $carpetaUsuario = "C:\CarpetasPersonales\$($u.Departamento)\$($u.Usuario)"
        if (-not (Test-Path $carpetaUsuario)) {
            New-Item -Path $carpetaUsuario -ItemType Directory | Out-Null
        }

        Write-Host "  [+] Creado: $($u.Usuario) -> OU=$($u.Departamento) | Grupo=$GroupName" -ForegroundColor Green
    } else {
        Write-Host "  [=] Ya existe: $($u.Usuario)" -ForegroundColor DarkGray
    }
}

Write-Host "  [+] Procesamiento de usuarios completado." -ForegroundColor Green