#!/bin/zsh
set -eu

script_dir="${0:A:h:h}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/source-a" "$tmp/source-c" "$tmp/volumes"
print -r -- a > "$tmp/source-a/file"
print -r -- c > "$tmp/source-c/file"
print -r -- "$tmp/source-a" > "$tmp/sources-a"
print -r -- "$tmp/source-c" > "$tmp/sources-c"
cp "$script_dir"/{macsafe.sh,init_macsafe.sh,profiles.sh} "$tmp/"
cat > "$tmp/vars.sh" <<'EOF'
PREFIX=""
BACKUP_DIR="$TEST_ROOT/images"
VAULT_SIZE="10g"
MAX_FILE_SIZE=""
EXCLUDE_FILE=""
KEEP_SNAPSHOTS=0
LOG_FILE="$TEST_ROOT/backup.log"
PROFILES=(a b c)
configure_profile() {
    MOUNT_POINT="$TEST_ROOT/mount-$1"
    SOURCES_FILE="$TEST_ROOT/sources-$1"
    if [[ "${COLLIDE:-}" == yes && "$1" == c ]]; then
        MOUNT_POINT="$TEST_ROOT/mount-a"
    fi
}
EOF
cat > "$tmp/bin/security" <<'EOF'
#!/bin/sh
if [ "$1" = find-generic-password ]; then
    printf '%s\n' test-password
fi
EOF
cat > "$tmp/bin/hdiutil" <<'EOF'
#!/bin/sh
case "$1" in
    attach)
        image=$2
        while [ "$#" -gt 0 ]; do
            if [ "$1" = -mountpoint ]; then
                shift
                mountpoint=$1
                break
            fi
            shift
        done
        profile=${image##*-}
        profile=${profile%.sparseimage}
        mkdir -p "$TEST_ROOT/volumes/$profile"
        ln -s "$TEST_ROOT/volumes/$profile" "$mountpoint"
        ;;
    detach)
        if [ "${FAIL_DETACH:-}" = yes ]; then
            echo "detach failed" >&2
            exit 1
        fi
        rm "$2"
        ;;
    create) printf '%s\n' "$*" >> "$TEST_ROOT/creates" ;;
    *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/security" "$tmp/bin/hdiutil"
export TEST_ROOT="$tmp" PATH="$tmp/bin:$PATH"

# Profile b has no sources file; c must still run after b fails.
if zsh "$tmp/macsafe.sh" > "$tmp/output" 2>&1; then
    print -u2 -- "A failed profile unexpectedly produced a successful run"
    exit 1
fi
[[ -f "$tmp/volumes/a/snapshots/latest$tmp/source-a/file" ]] || { cat "$tmp/output"; exit 1; }
[[ -f "$tmp/volumes/c/snapshots/latest$tmp/source-c/file" ]]
[[ ! -e "$tmp/mount-a" && ! -e "$tmp/mount-c" ]]
grep -q '\[b\] FEHLER: Konfig-Datei' "$tmp/backup.log"
grep -q '\[c\] Backup erfolgreich abgeschlossen' "$tmp/backup.log"

# A selected profile uses its own previous snapshot for hardlinks.
old="$tmp/volumes/a/snapshots/2000-01-01_000000"
rsync -aR "$tmp/source-a" "$old/"
ln -sfn "${old:t}" "$tmp/volumes/a/snapshots/latest"
sleep 1
zsh "$tmp/macsafe.sh" --profile a > "$tmp/output" 2>&1 || { cat "$tmp/output"; exit 1; }
[[ "$tmp/volumes/a/snapshots/latest$tmp/source-a/file" -ef "$old$tmp/source-a/file" ]]

if zsh "$tmp/macsafe.sh" --profile unknown > "$tmp/output" 2>&1; then exit 1; fi
grep -q 'unbekanntes Profil' "$tmp/output"
if COLLIDE=yes zsh "$tmp/macsafe.sh" > "$tmp/output" 2>&1; then exit 1; fi
grep -q 'wird mehrfach verwendet' "$tmp/output"

mkdir "$tmp/mount-a"
if zsh "$tmp/macsafe.sh" --profile a > "$tmp/output" 2>&1; then exit 1; fi
grep -q 'Mountpunkt .* bereits belegt' "$tmp/output"
rmdir "$tmp/mount-a"

sleep 1
if FAIL_DETACH=yes zsh "$tmp/macsafe.sh" --profile a > "$tmp/output" 2>&1; then exit 1; fi
grep -q '\[a\] FEHLER: Detach' "$tmp/backup.log"
rm "$tmp/mount-a"

if zsh "$tmp/init_macsafe.sh" > "$tmp/output" 2>&1; then exit 1; fi
grep -q 'Aufruf: .* --profile NAME' "$tmp/output"
printf 'password\npassword\n' | zsh "$tmp/init_macsafe.sh" --profile c > "$tmp/output" 2>&1 || { cat "$tmp/output"; exit 1; }
grep -q 'macsafe-c.sparseimage' "$tmp/creates"

print -- "Profile tests passed"
