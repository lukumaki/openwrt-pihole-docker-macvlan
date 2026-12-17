#!/bin/sh
# Backup, then restore, on throwaway folders with stub commands. Touches nothing real: sh tests/backup-restore.sh
set -eu
here="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/tmp" "$t/out" "$t/storage/pihole/etc-pihole"
printf '#!/bin/sh\necho 0\n' > "$t/bin/id"
for c in docker uci ip chown; do printf '#!/bin/sh\nexit 0\n' > "$t/bin/$c"; done
chmod +x "$t/bin/"*
for s in backup restore; do
    sed -e 's|/tmp|@TMP@|g' -e 's|/mnt/storage|@STORAGE@|g' "$here/scripts/$s.sh" |
        sed -e "s|@TMP@|$t/tmp|g" -e "s|@STORAGE@|$t/storage|g" > "$t/$s.sh"
done
p="$t/storage/pihole"
echo compose > "$p/compose.yaml"
echo env > "$p/.env"
echo lists > "$p/etc-pihole/gravity.db"

PATH="$t/bin:$PATH" sh "$t/backup.sh" "$t/out" > /dev/null
echo damaged > "$p/compose.yaml"
out="$(echo RESTORE | PATH="$t/bin:$PATH" sh "$t/restore.sh" "$t"/out/*.tar.gz)"

fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
check "compose.yaml is back in place"  '[ "$(cat "$p/compose.yaml")" = compose ]'
check ".env is back in place"          '[ "$(cat "$p/.env")" = env ]'
check "gravity.db is back in place"    '[ "$(cat "$p/etc-pihole/gravity.db")" = lists ]'
check "nothing is nested"              '[ ! -e "$p/pihole-compose" ] && [ ! -e "$p/etc-pihole/etc-pihole" ]'
check "old folder was kept"            '[ "$(cat "$p".before-restore-*/compose.yaml)" = damaged ]'
d="$(echo "$out" | grep -o "$t/tmp/openwrt-pihole-restore-diagnostics-[0-9-]*")"
check "diagnostics path exists"        '[ -n "$d" ] && [ -f "$d/README.txt" -o -f "$d/docker-networks.txt" ]'
exit $fail
