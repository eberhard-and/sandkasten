#!/bin/zsh
# Zentrale Konfiguration für init_macsafe.sh und macsafe.sh
# Wird per "source" eingebunden – nicht direkt ausführen.
# PREFIX = "test-" für Testzwecke, leer lassen für Standardpfade.
PREFIX=""
BACKUP_DIR="$HOME/${PREFIX}backups"
VAULT_PATH="$BACKUP_DIR/${PREFIX}macsafe.sparseimage"
VAULT_SIZE="10g"
VOLUME_NAME="${PREFIX}Macsafe"
MOUNT_POINT="/Volumes/$VOLUME_NAME"

KEYCHAIN_ACCOUNT="macsafe_${PREFIX}backup"
KEYCHAIN_SERVICE="Macsafe${PREFIX}VaultPassword"

# Datei mit den zu sichernden Verzeichnissen (eine Zeile pro Verzeichnis)
SOURCES_FILE="$MACSAFE_DIR/macsafe_sources.conf"

# Maximale Dateigröße für neue Snapshots, z. B. "500M" oder "2G".
# Leer lassen, um keine Größenbegrenzung anzuwenden.
MAX_FILE_SIZE="1G"

# Optional: Datei mit rsync-Ausschlussmustern; Beispiel: macsafe_excludes.conf_example.
# Leer lassen, um keine Verzeichnisse auszuschließen.
EXCLUDE_FILE="$MACSAFE_DIR/macsafe_excludes.conf"

# Anzahl der aufzubewahrenden Snapshots (0 = unbegrenzt)
KEEP_SNAPSHOTS=30

# Logdatei
LOG_FILE="$HOME/${PREFIX}macsafe.log"

# Leer: bisheriges einzelnes Image. Andernfalls alle aufgeführten Profile sichern.
# Beispiel: PROFILES=(dokumente entwicklung)
PROFILES=()

# Optionale Abweichungen von den gemeinsamen Einstellungen je Profil.
# Image, Volume, Keychain und Quelldatei erhalten automatisch eindeutige Namen.
configure_profile() {
    case "$1" in
        # dokumente) KEEP_SNAPSHOTS=14 ;;
        # entwicklung) MAX_FILE_SIZE="500M" ;;
    esac
}
