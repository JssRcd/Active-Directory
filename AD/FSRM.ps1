# ==========================================
# MODULO 5: GESTION DE ALMACENAMIENTO (FSRM)
# ==========================================
Write-Host "`n[*] MODULO 5: Configurando Cuotas y Apantallamiento FSRM..." -ForegroundColor Cyan

# Verificar que el modulo FSRM este disponible
if (-not (Get-Command New-FsrmQuota -ErrorAction SilentlyContinue)) {
    Write-Host "  [-] FSRM no esta instalado o el modulo no esta disponible." -ForegroundColor Red
    Write-Host "  [-] Ejecuta: Install-WindowsFeature -Name FS-Resource-Manager -IncludeManagementTools" -ForegroundColor Yellow
    return
}

$PathBase     = "C:\CarpetasPersonales"
$PathCuates   = "$PathBase\Cuates"
$PathNoCuates = "$PathBase\No_Cuates"

# Verificar que las carpetas existan (las crea Entorno.ps1)
foreach ($path in @($PathBase, $PathCuates, $PathNoCuates)) {
    if (-not (Test-Path $path)) {
        Write-Host "  [-] ERROR: La carpeta '$path' no existe. Ejecuta Entorno.ps1 primero." -ForegroundColor Red
        return
    }
}

# ------------------------------------------------------------------
# 1. CUOTAS DE DISCO (Hard Quota)
#
#    Hard Quota = el sistema rechaza la escritura cuando se alcanza
#    el limite. El usuario recibe un error y el archivo no se guarda.
#    Esto es lo que valida la rubrica (40%).
#
#    Cuates:    10 MB  (grupo privilegiado)
#    No_Cuates:  5 MB  (grupo restringido)
# ------------------------------------------------------------------
$quotas = @(
    @{ Path = $PathCuates;   Size = 10MB; Desc = "Cuota Cuates 10MB"    },
    @{ Path = $PathNoCuates; Size = 5MB;  Desc = "Cuota No_Cuates 5MB"  }
)

foreach ($q in $quotas) {
    $existente = Get-FsrmQuota -Path $q.Path -ErrorAction SilentlyContinue
    if (-not $existente) {
        New-FsrmQuota -Path $q.Path -Size $q.Size -SoftLimit $false -Description $q.Desc | Out-Null
        Write-Host "  [+] Cuota creada: $($q.Path) -> $($q.Size / 1MB) MB (Hard)" -ForegroundColor Green
    } else {
        Write-Host "  [=] Cuota ya existe en: $($q.Path)" -ForegroundColor DarkGray
    }
}

# ------------------------------------------------------------------
# 2. GRUPO DE EXTENSIONES BLOQUEADAS
#
#    Se agrega .msi ademas de .exe, .mp3 y .mp4 segun la rubrica.
#    El grupo define QUE se bloquea; el FileScreen define DONDE.
# ------------------------------------------------------------------
$fileGroupName = "BloqueoMultimedia_Ejecutables"
$extensiones   = @("*.mp3", "*.mp4", "*.exe", "*.msi")

$grupoExiste = Get-FsrmFileGroup -Name $fileGroupName -ErrorAction SilentlyContinue
if (-not $grupoExiste) {
    New-FsrmFileGroup -Name $fileGroupName -IncludePattern $extensiones | Out-Null
    Write-Host "  [+] Grupo FSRM creado: $fileGroupName" -ForegroundColor Green
    Write-Host "      Extensiones: $($extensiones -join ', ')" -ForegroundColor DarkGray
} else {
    # Actualizar el grupo si ya existe para asegurar que .msi este incluido
    Set-FsrmFileGroup -Name $fileGroupName -IncludePattern $extensiones | Out-Null
    Write-Host "  [=] Grupo FSRM actualizado: $fileGroupName" -ForegroundColor DarkGray
}

# ------------------------------------------------------------------
# 3. APANTALLAMIENTO ACTIVO (Active File Screen)
#
#    Se aplica sobre C:\CarpetasPersonales (raiz) con herencia
#    a las subcarpetas Cuates\ y No_Cuates\.
#
#    Active = $true significa que el bloqueo es EFECTIVO (rechaza
#    la escritura). Active = $false seria solo de auditoria.
#
#    Cuando un usuario intenta guardar un .mp3, .mp4, .exe o .msi,
#    FSRM genera un evento en el Visor de Eventos (ID 8215) que
#    es la evidencia que pide la rubrica (15% del documento).
# ------------------------------------------------------------------
$screenExiste = Get-FsrmFileScreen -Path $PathBase -ErrorAction SilentlyContinue
if (-not $screenExiste) {
    New-FsrmFileScreen `
        -Path         $PathBase `
        -IncludeGroup $fileGroupName `
        -Active:$true | Out-Null
    Write-Host "  [+] Apantallamiento activo aplicado en: $PathBase" -ForegroundColor Green
} else {
    # Actualizar para asegurar que usa el grupo correcto y esta en modo activo
    Set-FsrmFileScreen `
        -Path         $PathBase `
        -IncludeGroup $fileGroupName `
        -Active:$true | Out-Null
    Write-Host "  [=] Apantallamiento actualizado en: $PathBase" -ForegroundColor DarkGray
}

Write-Host "  [+] FSRM configurado correctamente." -ForegroundColor Green
Write-Host "  [i] Eventos de bloqueo: Visor de Eventos > Registro de Aplicaciones > SRMSVC (ID 8215)" -ForegroundColor Cyan