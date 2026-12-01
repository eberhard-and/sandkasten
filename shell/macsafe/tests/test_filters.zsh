#!/bin/zsh
set -eu

script_dir="${0:A:h:h}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/source with spaces/Caches" "$tmp/source with spaces/other" "$tmp/source with spaces/.m2/repository" "$tmp/source with spaces/another/.m2/repository" "$tmp/mount/snapshots"
print -n -- 12345 > "$tmp/source with spaces/at-limit"
print -n -- 123456 > "$tmp/source with spaces/above-limit"
print -n -- x > "$tmp/source with spaces/Caches/cached"
print -n -- x > "$tmp/source with spaces/other/Caches"
print -n -- x > "$tmp/source with spaces/.m2/repository/artifact"
print -n -- x > "$tmp/source with spaces/another/.m2/repository/artifact"
print -r -- "$tmp/source with spaces" > "$tmp/sources"
print -r -- 'Caches/' > "$tmp/excludes"
print -r -- "$tmp/source with spaces/.m2/repository/" >> "$tmp/excludes"

cat > "$tmp/bin/security" <<'EOF'
#!/bin/sh
printf '%s\n' test-password
EOF
cat > "$tmp/bin/hdiutil" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$tmp/bin/security" "$tmp/bin/hdiutil"
cp "$script_dir/macsafe.sh" "$tmp/macsafe.sh"
cat > "$tmp/vars.sh" <<'EOF'
SOURCES_FILE="$TEST_ROOT/sources"
LOG_FILE="$TEST_ROOT/backup.log"
VAULT_PATH="$TEST_ROOT/vault"
MOUNT_POINT="$TEST_ROOT/mount"
KEYCHAIN_ACCOUNT=test
KEYCHAIN_SERVICE=test
KEEP_SNAPSHOTS=0
MAX_FILE_SIZE="${TEST_MAX_FILE_SIZE-}"
EXCLUDE_FILE="${TEST_EXCLUDE_FILE-}"
EOF

export TEST_ROOT="$tmp"
export PATH="$tmp/bin:$PATH"
old="$tmp/mount/snapshots/2000-01-01_000000"
rsync -aR "$tmp/source with spaces" "$old/"
ln -s "${old:t}" "$tmp/mount/snapshots/latest"

export TEST_MAX_FILE_SIZE=5 TEST_EXCLUDE_FILE="$tmp/excludes"
zsh "$tmp/macsafe.sh" > "$tmp/output" 2>&1 || { cat "$tmp/output"; exit 1; }
latest="$tmp/mount/snapshots/latest"
saved="$latest$tmp/source with spaces"
[[ -f "$saved/at-limit" && ! -e "$saved/above-limit" ]]
[[ ! -e "$saved/Caches" && -f "$saved/other/Caches" ]]
[[ ! -e "$saved/.m2/repository" && -f "$saved/another/.m2/repository/artifact" ]]
[[ "$saved/at-limit" -ef "$old$tmp/source with spaces/at-limit" ]]
[[ -f "$old$tmp/source with spaces/above-limit" && -f "$old$tmp/source with spaces/Caches/cached" ]]
grep -q 'Backup erfolgreich abgeschlossen' "$tmp/backup.log"

export TEST_EXCLUDE_FILE="$tmp/missing"
if zsh "$tmp/macsafe.sh" > "$tmp/output" 2>&1; then
    print -u2 -- "Missing exclusion file unexpectedly succeeded"
    exit 1
fi
grep -q 'Ausschlussdatei .* nicht lesbar' "$tmp/backup.log"

print -- "Filter tests passed"
