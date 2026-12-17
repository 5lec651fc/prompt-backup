#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
bin="$repo_dir/bin/prompt-backup"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

fail() {
  printf 'not ok - %s\n' "$*" >&2
  exit 1
}

pass() {
  printf 'ok - %s\n' "$*"
}

snapshot_count() {
  find "$tmp/backups" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' '
}

mkdir -p "$tmp/prompts" "$tmp/backups"
printf 'alpha\n' > "$tmp/prompts/a.txt"
printf 'beta\n' > "$tmp/prompts/b.txt"
cat > "$tmp/config.toml" <<EOF
source_dir = "$tmp/prompts"
backup_dir = "$tmp/backups"
retention = 2
timestamp_format = "%Y%m%d-%H%M%S"
EOF

"$bin" --config "$tmp/config.toml"
count="$(snapshot_count)"
[[ "$count" -eq 1 ]] || fail "expected one snapshot, got $count"
pass "creates snapshot"

sleep 1
"$bin" --config "$tmp/config.toml"
sleep 1
"$bin" --config "$tmp/config.toml"
count="$(snapshot_count)"
[[ "$count" -eq 2 ]] || fail "expected retention to keep two snapshots, got $count"
pass "prunes old snapshots"

before="$(snapshot_count)"
sleep 1
"$bin" --config "$tmp/config.toml" --dry-run >/dev/null 2>&1
after="$(snapshot_count)"
[[ "$before" -eq "$after" ]] || fail "dry run changed snapshot count"
pass "dry run leaves tree unchanged"

mkdir -p "$tmp/other"
printf 'gamma\n' > "$tmp/other/c.txt"
sleep 1
PROMPT_BACKUP_SOURCE="$tmp/other" "$bin" --config "$tmp/config.toml" --keep 3
newest="$(find "$tmp/backups" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1)"
[[ -f "$newest/c.txt" ]] || fail "environment source override was not used"
pass "environment override"

cat > "$tmp/bad.toml" <<EOF
source_dir = "$tmp/prompts"
backup_dir = "$tmp/backups"
retention = 0
timestamp_format = "%Y%m%d-%H%M%S"
EOF
if "$bin" --config "$tmp/bad.toml" >/dev/null 2>&1; then
  fail "zero retention should fail"
fi
pass "rejects zero retention"

printf 'all tests passed\n'
