# ==========================================
# MODULO 3: CONTROL DE HORARIOS (ADSI NATIVO)
# ==========================================
Write-Host "`n[*] MODULO 3: Inyectando Horarios (Metodo ADSI Directo)..." -ForegroundColor Cyan

Import-Module ActiveDirectory
$domDN = (Get-ADDomain).DistinguishedName

# ------------------------------------------------------------------
# BYTES DUROS CALCULADOS PARA SINALOA (MST = UTC-7)
# Al estar estaticos, eliminamos cualquier bug de calculo de horas.
# ------------------------------------------------------------------

# Cuates: 08:00 a 15:00 MST
[byte[]]$CuatesBytes = @(0,128,63, 0,128,63, 0,128,63, 0,128,63, 0,128,63, 0,128,63, 0,128,63)

# No Cuates: 15:00 a 02:00 MST
[byte[]]$NoCuatesBytes = @(255,1,192, 255,1,192, 255,1,192, 255,1,192, 255,1,192, 255,1,192, 255,1,192)

Write-Host "  [*] Escribiendo en base de datos LDAP saltando bugs de PowerShell..." -ForegroundColor Yellow

# ------------------------------------------------------------------
# CUATES
# ------------------------------------------------------------------
$cuates = Get-ADUser -Filter * -SearchBase "OU=Cuates,$domDN" -ErrorAction SilentlyContinue
if ($cuates) {
    foreach ($user in $cuates) {
        try {
            # Inyeccion ADSI Directa (Imposible que falle con "el atributo ya existe")
            $adsiUser = [ADSI]"LDAP://$($user.DistinguishedName)"
            $adsiUser.Put("logonHours", $CuatesBytes)
            $adsiUser.SetInfo()
            Write-Host "  [+] Horario blindado (08:00-15:00) para: $($user.SamAccountName)" -ForegroundColor Green
        } catch {
            Write-Host "  [-] Error ADSI en $($user.SamAccountName): $_" -ForegroundColor Red
        }
    }
}

# ------------------------------------------------------------------
# NO CUATES
# ------------------------------------------------------------------
$noCuates = Get-ADUser -Filter * -SearchBase "OU=No_Cuates,$domDN" -ErrorAction SilentlyContinue
if ($noCuates) {
    foreach ($user in $noCuates) {
        try {
            $adsiUser = [ADSI]"LDAP://$($user.DistinguishedName)"
            $adsiUser.Put("logonHours", $NoCuatesBytes)
            $adsiUser.SetInfo()
            Write-Host "  [+] Horario blindado (15:00-02:00) para: $($user.SamAccountName)" -ForegroundColor Green
        } catch {
            Write-Host "  [-] Error ADSI en $($user.SamAccountName): $_" -ForegroundColor Red
        }
    }
}

Write-Host "  [+] Inyeccion ADSI de horarios completada con exito." -ForegroundColor Green