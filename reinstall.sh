#!/bin/bash

# ============================================================================
# SCRIPT REINSTALL BERSIH (CLEAN UNINSTALL & REINSTALL) GENIEACS MULTITAB V2
# ============================================================================

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Cek apakah dijalankan sebagai root
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}Harap jalankan script ini sebagai root (sudo bash reinstall.sh)${NC}"
    exit 1
fi

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
local_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
UBUNTU_VERSION=$(lsb_release -rs 2>/dev/null || echo "Unknown")
UBUNTU_CODENAME=$(lsb_release -cs 2>/dev/null || echo "Unknown")
ARCH=$(uname -m)

echo -e "${GREEN}============================================================================${NC}"
echo -e "${GREEN}==================  GENIEACS MULTITAB V2 - REINSTALL  ======================${NC}"
echo -e "${GREEN}==================  UNINSTALL BERSIH & REINSTALL FRESH  ====================${NC}"
echo -e "${GREEN}============================================================================${NC}"
echo -e "${GREEN}OS System : Ubuntu ${UBUNTU_VERSION} (${UBUNTU_CODENAME}) - ${ARCH}${NC}"
echo -e "${GREEN}IP Server : ${local_ip}${NC}"
echo -e "${GREEN}============================================================================${NC}"
echo -e "${YELLOW}Script ini akan menghapus instalasi lama secara bersih (Clean Uninstall)${NC}"
echo -e "${YELLOW}dan menginstal ulang Node.js, MongoDB, GenieACS Multitab V2 & Database.${NC}"
echo -e "${GREEN}============================================================================${NC}"
echo -e "${RED}⚠️  PERINGATAN: SELURUH DATABASE GENIEACS AKAN DIHAPUS PERMANEN, termasuk:${NC}"
echo -e "${RED}   • Semua data perangkat ONT/CPE, tag/lokasi, task, dan fault${NC}"
echo -e "${RED}   • User, permission, preset, provision, virtual parameter & config buatan sendiri${NC}"
echo -e "${RED}   ONT akan muncul lagi setelah inform berikutnya, tapi tag & riwayatnya hilang.${NC}"
echo -e "${YELLOW}   Backup dulu jika perlu: mongodump --db genieacs --out /root/backup-genieacs${NC}"
echo -e "${YELLOW}   Untuk update tanpa menghapus data perangkat, gunakan: sudo bash install.sh${NC}"
echo -e "${GREEN}============================================================================${NC}"
echo -e "${RED}Apakah Anda yakin ingin melakukan Reinstall bersih? (y/n)${NC}"
read confirmation

if [ "$confirmation" != "y" ]; then
    echo -e "${YELLOW}Proses reinstall dibatalkan.${NC}"
    exit 0
fi

for ((i = 3; i >= 1; i--)); do
    echo "Memulai proses reinstall dalam $i detik... (Ctrl+C untuk membatalkan)"
    sleep 1
done

# ============================================================================
# 1. FUNGSI UNINSTALL BERSIH
# ============================================================================
clean_uninstall() {
    echo -e "${BLUE}============================================================================${NC}"
    echo -e "${YELLOW}🧹 1. MELAKUKAN UNINSTALL BERSIH INSTALASI LAMA...${NC}"
    echo -e "${BLUE}============================================================================${NC}"

    # Stop dan Disable Layanan GenieACS
    echo -e "${YELLOW}-> Menghentikan layanan GenieACS...${NC}"
    systemctl stop genieacs-{cwmp,fs,ui,nbi} 2>/dev/null || true
    systemctl disable genieacs-{cwmp,fs,ui,nbi} 2>/dev/null || true

    # Hapus file unit systemd
    rm -f /etc/systemd/system/genieacs-*.service
    systemctl daemon-reload

    # Drop Database (MongoDB tetap jalan, dipakai ulang oleh install.sh)
    echo -e "${YELLOW}-> Membersihkan database MongoDB GenieACS...${NC}"
    mongosh genieacs --eval "db.dropDatabase()" 2>/dev/null || mongo genieacs --eval "db.dropDatabase()" 2>/dev/null || docker exec mongodb mongosh genieacs --quiet --eval "db.dropDatabase()" 2>/dev/null || docker exec mongodb mongo genieacs --quiet --eval "db.dropDatabase()" 2>/dev/null || {
        echo -e "${RED}❌ Gagal menghapus database genieacs (mongosh/mongo tidak tersedia). Reinstall berhenti; layanan GenieACS sudah dihentikan, jalankan ulang setelah shell MongoDB tersedia.${NC}"
        exit 1
    }

    # Hapus file konfigurasi & direktori GenieACS
    echo -e "${YELLOW}-> Membersihkan berkas dan direktori GenieACS...${NC}"
    rm -rf /opt/genieacs
    rm -rf /var/log/genieacs
    rm -f /etc/logrotate.d/genieacs
    rm -f /usr/bin/genieacs-* /usr/local/bin/genieacs-*

    # Hapus modul global genieacs
    echo -e "${YELLOW}-> Membersihkan modul GenieACS NPM...${NC}"
    NODE_MODULES_DIR=$(npm root -g 2>/dev/null || echo "/usr/lib/node_modules")
    rm -rf "$NODE_MODULES_DIR/genieacs"
    rm -rf /usr/local/lib/node_modules/genieacs

    echo -e "${GREEN}✅ Clean Uninstall selesai.${NC}"
}

# ============================================================================
# EKSEKUSI PROSES REINSTALL
# ============================================================================
clean_uninstall
exec bash "$SCRIPT_DIR/install.sh" -y
