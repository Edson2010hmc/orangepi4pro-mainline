#!/bin/bash
# ACT:restaura_unit_original | TGT:unit_systemd_que_sobe_Xorg | MOTIVO:regride_LD_LIBRARY_PATH_glamor
set -euo pipefail

UNIT="${1:?uso: $0 /etc/systemd/system/<unit-que-sobe-Xorg>.service}"
BACKUP="${UNIT}.bak_pre_gpu_xorg"

if [ ! -f "$BACKUP" ]; then
    echo "ERRO: backup nao encontrado em $BACKUP -- nada a reverter, abortando."
    exit 1
fi

cp -a "$BACKUP" "$UNIT"
echo "Unit restaurado a partir de: $BACKUP"

UNIT_NAME="$(basename "$UNIT")"
systemctl daemon-reload
systemctl restart "$UNIT_NAME"
sleep 4

echo "--- systemctl status ---"
systemctl is-active "$UNIT_NAME"

echo "--- unit atual ---"
grep -n "^Environment=" "$UNIT"

echo "--- processos Xorg ---"
pgrep -fa Xorg || echo "(Xorg nao encontrado -- possivel falha)"
