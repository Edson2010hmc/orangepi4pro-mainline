#!/bin/bash
# ACT:injeta_LD_LIBRARY_PATH | TGT:unit_systemd_que_sobe_Xorg | MOTIVO:glamor_vs_libs_genericas_powervr
set -euo pipefail

UNIT="${1:?uso: $0 /etc/systemd/system/<unit-que-sobe-Xorg>.service}"
BACKUP="${UNIT}.bak_pre_gpu_xorg"
LOG=/var/log/Xorg.0.log

if [ ! -f "$BACKUP" ]; then
    cp -a "$UNIT" "$BACKUP"
    echo "Backup criado: $BACKUP"
else
    echo "Backup ja existe (nao sobrescrito): $BACKUP"
fi

if grep -q "^Environment=LD_LIBRARY_PATH=" "$UNIT"; then
    echo "LD_LIBRARY_PATH ja presente no unit -- nada a fazer, abortando sem reiniciar."
    exit 0
fi

echo "Environment=LD_LIBRARY_PATH=/usr/local/lib:/usr/lib" >> "$UNIT"
echo "--- unit apos edicao ---"
grep -n "^Environment=" "$UNIT"

UNIT_NAME="$(basename "$UNIT")"
systemctl daemon-reload
systemctl restart "$UNIT_NAME"
sleep 4

echo "--- systemctl status ---"
systemctl is-active "$UNIT_NAME"

echo "--- Xorg.0.log (glamor/driver/erro) ---"
grep -iE "glamor|AccelMethod|modesetting:|GLX|DRI2|DRI3|\(EE\)" "$LOG" || echo "(nenhuma linha relevante encontrada)"

echo "--- processos Xorg ---"
pgrep -fa Xorg || echo "(Xorg nao encontrado -- possivel falha)"
