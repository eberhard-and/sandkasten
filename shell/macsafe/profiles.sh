#!/bin/zsh
# Gemeinsame Profilauswahl für Backup und Einrichtung.

macsafe_prepare_profile() {
    local name="$1"
    PROFILE="$name"
    VAULT_PATH="$BACKUP_DIR/${PREFIX}macsafe-${name}.sparseimage"
    VOLUME_NAME="${PREFIX}Macsafe-${name}"
    MOUNT_POINT="/Volumes/$VOLUME_NAME"
    KEYCHAIN_ACCOUNT="macsafe_${PREFIX}${name}_backup"
    KEYCHAIN_SERVICE="Macsafe${PREFIX}${name}VaultPassword"
    SOURCES_FILE="$MACSAFE_DIR/macsafe_sources_${name}.conf"
    configure_profile "$name"
}

macsafe_validate_profiles() {
    local name image mount
    local -a names
    local -A seen_names seen_images seen_mounts
    names=("${PROFILES[@]}")
    for name in "${names[@]}"; do
        if [[ ! "$name" =~ '^[A-Za-z0-9_-]+$' ]]; then
            print -u2 -- "Fehler: ungültiger Profilname: $name"
            return 1
        fi
        if [[ -n "${seen_names[$name]-}" ]]; then
            print -u2 -- "Fehler: Profil $name ist mehrfach konfiguriert"
            return 1
        fi
        seen_names[$name]=1
        source "$MACSAFE_DIR/vars.sh" || return 1
        macsafe_prepare_profile "$name" || return 1
        if [[ -z "$VAULT_PATH" || -z "$MOUNT_POINT" || -z "$KEYCHAIN_ACCOUNT" || -z "$KEYCHAIN_SERVICE" || -z "$SOURCES_FILE" ]]; then
            print -u2 -- "Fehler: unvollständige Konfiguration für Profil $name"
            return 1
        fi
        image="${VAULT_PATH:A}"
        mount="${MOUNT_POINT:A}"
        if [[ -n "${seen_images[$image]-}" || -n "${seen_mounts[$mount]-}" ]]; then
            print -u2 -- "Fehler: Image oder Mountpunkt für Profil $name wird mehrfach verwendet"
            return 1
        fi
        seen_images[$image]=1
        seen_mounts[$mount]=1
    done
    source "$MACSAFE_DIR/vars.sh"
}

macsafe_select_profile() {
    local name="$1" candidate
    for candidate in "${PROFILES[@]}"; do
        if [[ "$candidate" == "$name" ]]; then
            macsafe_prepare_profile "$name"
            return $?
        fi
    done
    print -u2 -- "Fehler: unbekanntes Profil: $name"
    return 1
}
