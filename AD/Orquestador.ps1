# ==========================================
#       SCRIPT MAESTRO ORQUESTADOR
# ==========================================
# Requisitos previos:
#   1. Ejecutar como Administrador en el Controlador de Dominio
#   2. Colocar C:\Temp\usuarios.csv antes de ejecutar
#   3. El servidor debe estar promovido a DC (ActiveDirectory.ps1 lo verifica)
# ==========================================

#Requires -RunAsAdministrator

Clear-Host
Write-Host "=======================================================" -ForegroundColor White -BackgroundColor DarkBlue
Write-Host "   DESPLIEGUE MODULAR - TAREA 08 - reprobados.local    " -ForegroundColor White -BackgroundColor DarkBlue
Write-Host "=======================================================" -ForegroundColor White -BackgroundColor DarkBlue

$ScriptPath = $PSScriptRoot

# Orden de ejecucion — el orden importa:
# ActiveDirectory debe ir primero (valida que el DC este listo).
# Entorno crea las carpetas que usan FSRM y CSV.
# Estructura_CSV crea usuarios antes de que Horarios y AppLocker los usen.
$Modulos = @(
    "ActiveDirectory.ps1",
    "Entorno.ps1",
    "Estructura_CSV.ps1",
    "Horarios.ps1",
    "SeguridadApplocker.ps1",
    "FSRM.ps1"
)

$errores = 0

foreach ($Modulo in $Modulos) {
    $RutaCompleta = Join-Path $ScriptPath $Modulo

    Write-Host "`n-------------------------------------------------------" -ForegroundColor DarkGray

    if (Test-Path $RutaCompleta) {
        try {
            & $RutaCompleta
        } catch {
            Write-Host "  [-] ERROR en $Modulo : $_" -ForegroundColor Red
            $errores++
        }
    } else {
        Write-Host "  [-] No se encontro el modulo: $RutaCompleta" -ForegroundColor Red
        $errores++
    }
}

# Forzar actualizacion de directivas en el servidor
Write-Host "`n[*] Aplicando directivas de grupo en el servidor..." -ForegroundColor Yellow
gpupdate /force | Out-Null
Write-Host "  [+] gpupdate ejecutado." -ForegroundColor Green

Write-Host "`n=======================================================" -ForegroundColor White -BackgroundColor DarkBlue
if ($errores -eq 0) {
    Write-Host "   DESPLIEGUE COMPLETADO SIN ERRORES                    " -ForegroundColor White -BackgroundColor DarkBlue
} else {
    Write-Host "   DESPLIEGUE FINALIZADO CON $errores ERROR(ES) - REVISAR ARRIBA " -ForegroundColor Yellow -BackgroundColor DarkRed
}
Write-Host "=======================================================" -ForegroundColor White -BackgroundColor DarkBlue
Write-Host ""
Write-Host "  Proximos pasos:" -ForegroundColor Cyan
Write-Host "  1. Une los clientes al dominio (Add-Computer o realmd)" -ForegroundColor White
Write-Host "  2. En cada cliente Windows: gpupdate /force" -ForegroundColor White
Write-Host "  3. Verifica AppLocker: Get-AppLockerPolicy -Effective | fl" -ForegroundColor White
Write-Host "  4. Verifica cuotas: Get-FsrmQuota -Path C:\CarpetasPersonales\*" -ForegroundColor White
Write-Host "  5. Revisa eventos FSRM: Visor Eventos > Aplicacion > SRMSVC ID 8215" -ForegroundColor White