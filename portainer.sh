#!/usr/bin/env bash
set -e

# ------------------------------------------------------------
# CONFIG
# ------------------------------------------------------------
CTID=${1:-250}
HOSTNAME="portainer"
STORAGE="local-lvm"
TEMPLATE="local:vztmpl/debian-12-standard_12.2-1_amd64.tar.zst"
MEMORY="1024"
CORES="2"
DISK="8"

# ------------------------------------------------------------
# CHECKS
# ------------------------------------------------------------
echo "[i] Erstelle Portainer LXC Container auf Proxmox..."

if pct status $CTID &>/dev/null; then
    echo "[!] Container $CTID existiert bereits!"
    exit 1
fi

# ------------------------------------------------------------
# CREATE LXC
# ------------------------------------------------------------
pct create $CTID $TEMPLATE \
    --hostname $HOSTNAME \
    --cores $CORES \
    --memory $MEMORY \
    --storage $STORAGE \
    --rootfs $DISK"G" \
    --net0 name=eth0,bridge=vmbr0,ip=dhcp \
    --features nesting=1,keyctl=1 \
    --unprivileged 1

echo "[i] Container wurde erstellt."

# ------------------------------------------------------------
# START CONTAINER
# ------------------------------------------------------------
pct start $CTID
sleep 5

# ------------------------------------------------------------
# INSTALL DOCKER INSIDE LXC
# ------------------------------------------------------------
echo "[i] Installiere Docker im Container..."

pct exec $CTID -- bash -c "
apt-get update && apt-get install -y \
    ca-certificates curl gnupg lsb-release
"

pct exec $CTID -- bash -c "
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
echo \
  \"deb [arch=\$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/debian \$(lsb_release -cs) stable\" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
"

echo "[i] Docker wurde installiert."

# ------------------------------------------------------------
# INSTALL PORTAINER
# ------------------------------------------------------------
echo "[i] Installiere Portainer..."

pct exec $CTID -- bash -c "
docker volume create portainer_data
docker run -d \
  -p 8000:8000 \
  -p 9443:9443 \
  --name portainer \
  --restart=always \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v portainer_data:/data \
  portainer/portainer-ce:latest
"

echo "[i] Portainer läuft! Zugriff unter:"
echo "    https://<IP-des-Containers>:9443"

# ------------------------------------------------------------
# OPTIONAL: AUTOSTART
# ------------------------------------------------------------
pct set $CTID --onboot 1
echo "[i] Autostart aktiviert."

echo "[✔] Installation abgeschlossen!"
