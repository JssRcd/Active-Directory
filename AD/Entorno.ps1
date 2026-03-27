# ==========================================
# MODULO 1: PREPARACION DEL ENTORNO
# ==========================================
Write-Host "[*] MODULO 1: Configurando Entorno Base..." -ForegroundColor Cyan

# 1. Zona Horaria (MST -07:00) — critico para LogonHours en UTC
Set-TimeZone -Id "Mountain Standard Time (Mexico)"
Write-Host "  [+] Zona horaria ajustada a MST (UTC-07:00)." -ForegroundColor Green

# 2. Instalar FSRM si no esta presente
if (-not (Get-WindowsFeature -Name FS-Resource-Manager).InstallState -eq "Installed") {
    Write-Host "  [*] Instalando File Server Resource Manager (FSRM)..." -ForegroundColor Yellow
    Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools | Out-Null
    Write-Host "  [+] FSRM instalado." -ForegroundColor Green
} else {
    Write-Host "  [+] FSRM ya instalado." -ForegroundColor Green
}

# 3. Crear estructura de carpetas personales para FSRM
$PathBase     = "C:\CarpetasPersonales"
$PathCuates   = "$PathBase\Cuates"
$PathNoCuates = "$PathBase\No_Cuates"

foreach ($path in @($PathBase, $PathCuates, $PathNoCuates)) {
    if (-not (Test-Path $path)) {
        New-Item -Path $path -ItemType Directory | Out-Null
        Write-Host "  [+] Carpeta creada: $path" -ForegroundColor Green
    }
}

# 4. Compartir la carpeta base en red (acceso autenticado de dominio)
if (-not (Get-SmbShare -Name "CarpetasPersonales" -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name "CarpetasPersonales" -Path $PathBase -ChangeAccess "Usuarios del dominio" | Out-Null
    Write-Host "  [+] Carpeta '$PathBase' compartida como \\servidor\CarpetasPersonales" -ForegroundColor Green
} else {
    Write-Host "  [+] Recurso compartido CarpetasPersonales ya existe." -ForegroundColor Green
}

# 5. Crear C:\Temp para archivos de trabajo de los modulos
if (-not (Test-Path "C:\Temp")) {
    New-Item -Path "C:\Temp" -ItemType Directory | Out-Null
    Write-Host "  [+] Carpeta C:\Temp creada." -ForegroundColor Green
}