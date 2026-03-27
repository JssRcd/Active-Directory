#!/bin/bash

# =================================================================
# SCRIPT DE INTEGRACION: FEDORA A ACTIVE DIRECTORY (reprobados.local)
# =================================================================

DOMINIO="reprobados.local"
ADMIN_USER="Administrador" # Usuario con permisos para unir al dominio

echo "[*] 1. Instalando dependencias (realmd, sssd, adcli, oddjob)..."
dnf install -y realmd sssd adcli oddjob oddjob-mkhomedir samba-common-tools

echo -e "\n[*] 2. Verificando descubrimiento del dominio..."
realm discover $DOMINIO
if [ $? -ne 0 ]; then
    echo "[!] ERROR: No se encuentra $DOMINIO. Verifica que el DNS sea 10.0.5.10"
    exit 1
fi

echo -e "\n[*] 3. Uniendo Fedora al Active Directory..."
echo "--> Ingresa la contraseña de $ADMIN_USER de Windows Server:"
realm join $DOMINIO -U $ADMIN_USER

echo -e "\n[*] 4. Configurando SSSD (/etc/sssd/sssd.conf)..."
# Modificamos el fallback_homedir tal como lo pide la rúbrica
sed -i 's|^fallback_homedir.*|fallback_homedir = /home/%u@%d|g' /etc/sssd/sssd.conf

# Reiniciamos SSSD para aplicar los cambios
systemctl restart sssd

echo -e "\n[*] 5. Habilitando la creacion automatica de carpetas de usuario..."
systemctl enable --now oddjobd
authselect enable-feature with-mkhomedir
authselect apply-changes

echo -e "\n[*] 6. Configurando permisos SUDO para usuarios del AD..."
# Le damos permisos de sudo al grupo "Domain Users" (o cambialo por "Domain Admins")
echo "%domain\ users@${DOMINIO} ALL=(ALL) ALL" > /etc/sudoers.d/ad-admins

# Los archivos sudoers requieren permisos estrictos (lectura solo para root)
chmod 0440 /etc/sudoers.d/ad-admins

echo -e "\n[+++] ¡Listo! El equipo ahora pertenece a $DOMINIO"