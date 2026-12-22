#!/bin/zsh
set -eu

script_dir="${0:A:h:h}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/source" "$tmp/mount/snapshots/2000-01-01_000000"
print -r -- "$tmp/source" > "$tmp/sources"
ln -s 2000-01-01_000000 "$tmp/mount/snapshots/latest"
cp "$script_dir/macsafe.sh" "$tmp/macsafe.sh"
cat > "$tmp/vars.sh" <<'EOF'
SOURCES_FILE="$TEST_ROOT/sources"
LOG_FILE="$TEST_ROOT/backup.log"
VAULT_PATH="$TEST_ROOT/vault"
MOUNT_POINT="$TEST_ROOT/mount"
KEYCHAIN_ACCOUNT=test
KEYCHAIN_SERVICE=test
KEEP_SNAPSHOTS=0
MAX_FILE_SIZE=""
EXCLUDE_FILE=""
EOF
cat > "$tmp/bin/security" <<'EOF'
#!/bin/sh
printf '%s\n' test-password
EOF
cat > "$tmp/bin/hdiutil" <<'EOF'
#!/bin/sh
exit 0
EOF
cat > "$tmp/bin/rsync" <<'EOF'
#!/bin/sh
ulimit -Sn > "$TEST_ROOT/rsync-limit"
echo "copy_file fromfd: openat: Too many open files" >&2
exit 11
EOF
chmod +x "$tmp/bin/security" "$tmp/bin/hdiutil" "$tmp/bin/rsync"

export TEST_ROOT="$tmp" PATH="$tmp/bin:$PATH"
if (ulimit -Sn 256; zsh "$tmp/macsafe.sh") > "$tmp/output" 2>&1; then
    print -u2 -- "Failing rsync unexpectedly succeeded"
    exit 1
fi
[[ "$(<"$tmp/rsync-limit")" == 4096 ]]
! grep -q 'Diagnose:' "$tmp/backup.log"
grep -q 'copy_file fromfd: openat: Too many open files' "$tmp/backup.log"
grep -q 'rsync fehlgeschlagen (Exit-Code 11)' "$tmp/backup.log"
[[ "$(readlink "$tmp/mount/snapshots/latest")" == 2000-01-01_000000 ]]

if (ulimit -Sn 256; ulimit -Hn 512; zsh "$tmp/macsafe.sh") > "$tmp/output" 2>&1; then
    print -u2 -- "Failing rsync unexpectedly succeeded with capped hard limit"
    exit 1
fi
[[ "$(<"$tmp/rsync-limit")" == 512 ]]
grep -q 'Hard-Limit begrenzt das Dateilimit auf 512 statt 4096' "$tmp/backup.log"

print -- "File limit tests passed"
