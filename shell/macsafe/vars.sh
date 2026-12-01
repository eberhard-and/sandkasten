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
SOURCES_FILE="${0:A:h}/macsafe_sources.conf"

# Maximale Dateigröße für neue Snapshots, z. B. "500M" oder "2G".
# Leer lassen, um keine Größenbegrenzung anzuwenden.
MAX_FILE_SIZE="1G"

# Optional: Datei mit rsync-Ausschlussmustern; Beispiel: macsafe_excludes.conf_example.
# Leer lassen, um keine Verzeichnisse auszuschließen.
EXCLUDE_FILE="${0:A:h}/macsafe_excludes.conf"

# Anzahl der aufzubewahrenden Snapshots (0 = unbegrenzt)
KEEP_SNAPSHOTS=30

# Logdatei
LOG_FILE="$HOME/${PREFIX}macsafe.log"
