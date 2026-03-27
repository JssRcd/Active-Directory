# ==========================================
# MODULO 0: VERIFICACION E INSTALACION DE AD
# ==========================================
Write-Host "[*] MODULO 0: Verificando Active Directory..." -ForegroundColor Cyan

$NombreDominio = "reprobados.local"
$NetBios       = "REPROBADOS"

# Verificar si el Rol de AD DS esta instalado
$ADRole = Get-WindowsFeature -Name AD-Domain-Services

if ($ADRole.InstallState -eq "Installed") {
    Write-Host "  [+] Rol AD-DS ya instalado." -ForegroundColor Green

    try {
        $Domain = Get-ADDomain -ErrorAction Stop
        Write-Host "  [+] Controlador de Dominio operativo: $($Domain.DNSRoot)" -ForegroundColor Green
    } catch {
        Write-Host "  [-] Rol instalado pero servidor NO promovido a DC." -ForegroundColor Red
        Write-Host "  [!] Ejecuta manualmente Install-ADDSForest o revisa el log." -ForegroundColor Yellow
    }
} else {
    Write-Host "  [-] AD-DS no encontrado. Instalando rol..." -ForegroundColor Yellow
    Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools | Out-Null
    Write-Host "  [+] Rol AD-DS instalado." -ForegroundColor Green

    Write-Host "  [*] Promoviendo a Controlador de Dominio ($NombreDominio)..." -ForegroundColor Yellow
    Write-Host "  [!] ATENCION: El servidor se reiniciara al finalizar." -ForegroundColor Red

    $AdminPassword = ConvertTo-SecureString "Reprobados.2026" -AsPlainText -Force

    Install-ADDSForest `
        -DomainName                    $NombreDominio `
        -DomainNetbiosName             $NetBios `
        -SafeModeAdministratorPassword $AdminPassword `
        -InstallDns:$true `
        -Force:$true
}