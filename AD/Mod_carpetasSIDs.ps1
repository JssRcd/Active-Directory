Write-Host "[*] Configurando Carpetas con SIDs a prueba de idiomas..." -ForegroundColor Cyan

# 1. Resolver SIDs universales al idioma local del Servidor
$sidAdmins  = New-Object System.Security.Principal.SecurityIdentifier("S-1-5-32-544")
$sidSystem  = New-Object System.Security.Principal.SecurityIdentifier("S-1-5-18")
$nombreAdmins = $sidAdmins.Translate([System.Security.Principal.NTAccount]).Value
$nombreSystem = $sidSystem.Translate([System.Security.Principal.NTAccount]).Value

Write-Host "  [+] Grupo Administradores detectado como: $nombreAdmins" -ForegroundColor Green

# 2. Crear y compartir la carpeta raiz
$rutaRaiz = "C:\CarpetasPersonales"
if (-not (Test-Path $rutaRaiz)) { New-Item -ItemType Directory -Path $rutaRaiz | Out-Null }

$share = Get-SmbShare -Name "CarpetasPersonales" -ErrorAction SilentlyContinue
if (-not $share) {
    New-SmbShare -Name "CarpetasPersonales" -Path $rutaRaiz -FullAccess $nombreAdmins -ChangeAccess "Everyone" | Out-Null
    Write-Host "  [+] Recurso compartido creado con exito." -ForegroundColor Green
}

# 3. Aplicar permisos NTFS indestructibles a la raiz
$aclRaiz = Get-Acl $rutaRaiz
$aclRaiz.SetAccessRuleProtection($true, $false) # Romper herencia

$ruleAdmins = New-Object System.Security.AccessControl.FileSystemAccessRule($sidAdmins, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")
$ruleSystem = New-Object System.Security.AccessControl.FileSystemAccessRule($sidSystem, "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")

$aclRaiz.AddAccessRule($ruleAdmins)
$aclRaiz.AddAccessRule($ruleSystem)
Set-Acl -Path $rutaRaiz -AclObject $aclRaiz

Write-Host "[+] Carpetas blindadas correctamente usando SIDs." -ForegroundColor Green