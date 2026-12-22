#!/bin/zsh
# Inkrementelles Snapshot-Backup in das verschlüsselte Image.
# Jeder Lauf erzeugt snapshots/<Zeitstempel>/ mit vollständigem Stand;
# unveränderte Dateien werden per Hardlink auf den vorherigen Snapshot
# referenziert (belegen keinen zusätzlichen Platz),
# - geänderte Dateien werden neu gespeichert
# – alte Versionen bleiben im älteren Snapshot erhalten.
# - Schlägt rsync fehl, wird der unvollständige Snapshot wieder entfernt.
#
# Hinweis: Für den kurzen Moment, in dem das Passwort in der Keychain abgelegt wird,
# ist es in der Prozessliste sichtbar.
# Version 1.1, 2026-12-09 fixed: Too many open files

MACSAFE_DIR="${0:A:h}"
source "$MACSAFE_DIR/vars.sh" || { echo "Fehler: vars.sh nicht gefunden" >&2; exit 1; }
setopt extended_glob
PROFILE=""

if (( ${#PROFILES} > 0 )); then
    source "${0:A:h}/profiles.sh" || exit 1
    macsafe_validate_profiles || exit 1
    if (( $# == 0 )); then
        overall_rc=0
        for profile in "${PROFILES[@]}"; do
            zsh "$0" --profile "$profile" || overall_rc=1
        done
        exit $overall_rc
    fi
    if (( $# != 2 )) || [[ "$1" != "--profile" ]]; then
        print -u2 -- "Aufruf: $0 [--profile NAME]"
        exit 1
    fi
    macsafe_select_profile "$2" || exit 1
elif (( $# != 0 )); then
    print -u2 -- "Fehler: keine Profile konfiguriert; Aufruf: $0"
    exit 1
fi

mkdir -p "${LOG_FILE:h}"
ERR_TMP=$(mktemp -t macsafe) || exit 1
trap 'rm -f "$ERR_TMP"' EXIT

# Zeile mit Zeitstempel ins Log und auf die Konsole schreiben
log() {
    local line="$(date '+%Y-%m-%d %H:%M:%S') ${PROFILE:+[$PROFILE] }$*"
    print -r -- "$line"
    print -r -- "$line" >> "$LOG_FILE"
}
log_error() {
    local line="$(date '+%Y-%m-%d %H:%M:%S') ${PROFILE:+[$PROFILE] }FEHLER: $*"
    print -r -- "$line" >&2
    print -r -- "$line" >> "$LOG_FILE"
}
# Inhalt von $ERR_TMP (stderr eines Befehls) zeilenweise als Fehler protokollieren
log_error_output() {
    local l
    while IFS= read -r l; do
        [[ -n "$l" ]] && log_error "  $l"
    done < "$ERR_TMP"
}
fail() {
    log_error "$*"
    exit 1
}

log "Backup gestartet"

# Quellverzeichnisse aus Konfig-Datei lesen
[[ -r "$SOURCES_FILE" ]] || fail "Konfig-Datei $SOURCES_FILE nicht lesbar"
SOURCES=()
while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%\#*}"                                  # Kommentare entfernen
    line="${${line##[[:space:]]#}%%[[:space:]]#}"        # trimmen
    [[ -z "$line" ]] && continue
    # Pfad unverändert verwenden; falls nicht vorhanden, Quoting ("..", '..', \ ) entfernen
    dir="${line/#\~/$HOME}"
    if [[ ! -d "$dir" ]]; then
        dir="${(Q)line}"
        dir="${dir/#\~/$HOME}"
    fi
    if [[ -d "$dir" ]]; then
        SOURCES+=("$dir")
    else
        log "WARNUNG: $line existiert nicht – übersprungen"
    fi
done < "$SOURCES_FILE"

(( ${#SOURCES} > 0 )) || fail "keine gültigen Verzeichnisse in $SOURCES_FILE"

FILTER_OPT=()
if [[ -n "$MAX_FILE_SIZE" ]]; then
    FILTER_OPT+=("--max-size=$MAX_FILE_SIZE")
    log "Maximale Dateigröße: $MAX_FILE_SIZE"
fi
if [[ -n "$EXCLUDE_FILE" ]]; then
    [[ -f "$EXCLUDE_FILE" && -r "$EXCLUDE_FILE" ]] || fail "Ausschlussdatei $EXCLUDE_FILE nicht lesbar"
    FILTER_OPT+=("--exclude-from=$EXCLUDE_FILE")
    log "Ausschlussdatei: $EXCLUDE_FILE"
fi

# Passwort aus Keychain
PASSWORD=$(security find-generic-password -a "$KEYCHAIN_ACCOUNT" -s "$KEYCHAIN_SERVICE" -w 2>/dev/null)
[[ -n "$PASSWORD" ]] || fail "Passwort nicht in Keychain gefunden"

# Profile dürfen kein bereits belegtes Volume versehentlich als Ziel verwenden.
if [[ -n "$PROFILE" && ( -e "$MOUNT_POINT" || -L "$MOUNT_POINT" ) ]]; then
    unset PASSWORD
    fail "Mountpunkt $MOUNT_POINT ist bereits belegt; Image zuerst aushängen"
fi

# Mounten (im bisherigen Einzel-Image-Modus auch bereits eingehängt zulassen)
if [[ ! -d "$MOUNT_POINT" ]]; then
    if [[ -n "$PROFILE" ]]; then
        printf '%s' "$PASSWORD" | hdiutil attach "$VAULT_PATH" -stdinpass -nobrowse -mountpoint "$MOUNT_POINT" >/dev/null 2>"$ERR_TMP"
    else
        printf '%s' "$PASSWORD" | hdiutil attach "$VAULT_PATH" -stdinpass -nobrowse >/dev/null 2>"$ERR_TMP"
    fi
    ATTACH_RC=$?
else
    ATTACH_RC=0
fi
unset PASSWORD

if (( ATTACH_RC != 0 )) || [[ ! -d "$MOUNT_POINT" ]]; then
    log_error_output
    fail "Mount von $VAULT_PATH fehlgeschlagen"
fi

SNAP_ROOT="$MOUNT_POINT/snapshots"
DEST="$SNAP_ROOT/$(date +%Y-%m-%d_%H%M%S)"
LATEST="$SNAP_ROOT/latest"
mkdir -p "$SNAP_ROOT"

LINK_OPT=()
[[ -d "$LATEST" ]] && LINK_OPT=(--link-dest="${LATEST:A}")

SOFT_LIMIT=$(ulimit -Sn)
HARD_LIMIT=$(ulimit -Hn)
if [[ "$SOFT_LIMIT" == <-> ]] && (( SOFT_LIMIT < 4096 )); then
    TARGET_LIMIT=4096
    if [[ "$HARD_LIMIT" == <-> ]] && (( HARD_LIMIT < TARGET_LIMIT )); then
        TARGET_LIMIT=$HARD_LIMIT
    fi
    if (( TARGET_LIMIT > SOFT_LIMIT )); then
        if ! ulimit -Sn "$TARGET_LIMIT" 2>"$ERR_TMP"; then
            log "WARNUNG: Dateilimit konnte nicht auf $TARGET_LIMIT erhöht werden: $(<"$ERR_TMP")"
        fi
    fi
    if (( TARGET_LIMIT < 4096 )); then
        log "WARNUNG: Hard-Limit begrenzt das Dateilimit auf $TARGET_LIMIT statt 4096"
    fi
fi
# -R: vollständigen Pfad übernehmen (verhindert Kollisionen gleichnamiger Verzeichnisse)
STATS=$(rsync -aR --stats "${FILTER_OPT[@]}" "${LINK_OPT[@]}" "${SOURCES[@]}" "$DEST/" 2>"$ERR_TMP")
RSYNC_RC=$?
if (( RSYNC_RC == 0 )); then
    ln -sfn "${DEST:t}" "$LATEST"
    # "Number of files transferred" (openrsync) bzw. "Number of regular files transferred" (GNU rsync)
    COPIED=$(print -r -- "$STATS" | sed -n 's/^Number of .*files transferred: *//p' | tr -d ',.' | head -1)
    log "Snapshot ${DEST:t} erstellt – ${COPIED:-?} Datei(en) kopiert"
    RC=0
else
    log_error_output
    log_error "rsync fehlgeschlagen (Exit-Code $RSYNC_RC) – unvollständiger Snapshot wird entfernt"
    rm -rf "$DEST"
    RC=1
fi

# Alte Snapshots aufräumen
if (( RC == 0 && KEEP_SNAPSHOTS > 0 )); then
    snaps=("$SNAP_ROOT"/<->-<->-<->_<->(N/On))           # neueste zuerst
    for old in "${snaps[@]:$KEEP_SNAPSHOTS}"; do
        rm -rf "$old" && log "alter Snapshot ${old:t} gelöscht"
    done
fi

if ! hdiutil detach "$MOUNT_POINT" >/dev/null 2>"$ERR_TMP"; then
    log_error_output
    log_error "Detach von $MOUNT_POINT fehlgeschlagen"
    RC=1
fi

if (( RC == 0 )); then
    log "Backup erfolgreich abgeschlossen"
else
    log_error "Backup mit Fehlern beendet"
fi
exit $RC
