#!/usr/bin/env bash
# Shared implementation for prompt-backup.

usage() {
  cat <<'EOF'
prompt-backup - timestamped prompt directory snapshots

Usage:
  prompt-backup [options]

Options:
  --config PATH   TOML config file (default: config/prompt-backup.toml)
  --source PATH   Prompt directory to back up
  --dest PATH     Backup root directory
  --keep N        Number of snapshots to retain
  --dry-run       Print planned actions without writing
  -h, --help      Show this help

Environment:
  PROMPT_BACKUP_CONFIG, PROMPT_BACKUP_SOURCE, PROMPT_BACKUP_DEST, PROMPT_BACKUP_KEEP
EOF
}

log() {
  printf '%s\n' "$*" >&2
}

die() {
  log "error: $*"
  exit 1
}

config_get() {
  local key="$1" file="$2"
  awk -v key="$key" '
    /^[[:space:]]*#/ { next }
    index($0, "=") == 0 { next }
    {
      line = $0
      sub(/[[:space:]]*#.*$/, "", line)
      eq = index(line, "=")
      k = substr(line, 1, eq - 1)
      v = substr(line, eq + 1)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
      if (k != key) next
      if (v ~ /^".*"$/) { v = substr(v, 2, length(v) - 2) }
      print v
      exit
    }
  ' "$file"
}

expand_path() {
  local path="$1"
  case "$path" in
    "~") printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s\n' "$HOME/${path#~/}" ;;
    *) printf '%s\n' "$path" ;;
  esac
}

load_config() {
  local file="$1" v
  [[ -f "$file" ]] || die "config not found: $file"
  v="$(config_get source_dir "$file")"
  if [[ -n "$v" ]]; then source_dir="$v"; fi
  v="$(config_get backup_dir "$file")"
  if [[ -n "$v" ]]; then backup_dir="$v"; fi
  v="$(config_get retention "$file")"
  if [[ -n "$v" ]]; then retention="$v"; fi
  v="$(config_get timestamp_format "$file")"
  if [[ -n "$v" ]]; then timestamp_format="$v"; fi
}

parse_args() {
  while (($#)); do
    case "$1" in
      --config)
        (($# >= 2)) || die "--config requires a path"
        config_file="$2"
        shift 2
        ;;
      --source)
        (($# >= 2)) || die "--source requires a path"
        cli_source="$2"
        shift 2
        ;;
      --dest)
        (($# >= 2)) || die "--dest requires a path"
        cli_dest="$2"
        shift 2
        ;;
      --keep)
        (($# >= 2)) || die "--keep requires a number"
        cli_keep="$2"
        shift 2
        ;;
      --dry-run)
        dry_run=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
}

validate_config() {
  [[ -d "$source_dir" ]] || die "source directory not found: $source_dir"
  [[ "$retention" =~ ^[0-9]+$ ]] || die "retention must be a number"
  (( retention > 0 )) || die "retention must be greater than zero"
  [[ -n "$timestamp_format" ]] || die "timestamp_format must not be empty"
  [[ "$source_dir" != "$backup_dir" ]] || die "source and backup directories must differ"
  case "$backup_dir/" in
    "$source_dir/"*) die "backup directory must not be inside source directory" ;;
  esac
}

prune_backups() {
  local backups=() dir total remove_count i
  [[ -d "$backup_dir" ]] || return 0
  while IFS= read -r dir; do
    if [[ -f "$dir/.prompt-backup-manifest" ]]; then
      backups+=("$dir")
    fi
  done < <(find "$backup_dir" -mindepth 1 -maxdepth 1 -type d -print | sort)
  total=${#backups[@]}
  if (( total <= retention )); then
    return 0
  fi
  remove_count=$((total - retention))
  for ((i = 0; i < remove_count; i++)); do
    if (( dry_run )); then
      log "dry-run: remove ${backups[i]}"
    else
      rm -rf -- "${backups[i]}"
      log "removed ${backups[i]}"
    fi
  done
}

make_snapshot() {
  local stamp dest_dir manifest count
  stamp="$(date +"$timestamp_format")"
  dest_dir="$backup_dir/$stamp"
  if [[ -e "$dest_dir" ]]; then
    dest_dir="${dest_dir}-$$"
  fi
  if (( dry_run )); then
    log "dry-run: snapshot $source_dir -> $dest_dir"
    prune_backups
    return 0
  fi
  mkdir -p -- "$backup_dir"
  mkdir -- "$dest_dir"
  cp -R -- "$source_dir/." "$dest_dir/"
  count="$(find "$dest_dir" -type f | wc -l | tr -d ' ')"
  manifest="$dest_dir/.prompt-backup-manifest"
  {
    printf 'source=%s\n' "$source_dir"
    printf 'created=%s\n' "$stamp"
    printf 'files=%s\n' "$count"
  } > "$manifest"
  log "created $dest_dir ($count files)"
  prune_backups
}

main() {
  local config_file
  config_file="${PROMPT_BACKUP_CONFIG:-$repo_dir/config/prompt-backup.toml}"
  source_dir=""
  backup_dir=""
  retention="7"
  timestamp_format="%Y%m%d-%H%M%S"
  cli_source=""
  cli_dest=""
  cli_keep=""
  dry_run=0
  parse_args "$@"
  load_config "$config_file"

  if [[ -n "${PROMPT_BACKUP_SOURCE:-}" ]]; then source_dir="$PROMPT_BACKUP_SOURCE"; fi
  if [[ -n "${PROMPT_BACKUP_DEST:-}" ]]; then backup_dir="$PROMPT_BACKUP_DEST"; fi
  if [[ -n "${PROMPT_BACKUP_KEEP:-}" ]]; then retention="$PROMPT_BACKUP_KEEP"; fi

  if [[ -n "$cli_source" ]]; then source_dir="$cli_source"; fi
  if [[ -n "$cli_dest" ]]; then backup_dir="$cli_dest"; fi
  if [[ -n "$cli_keep" ]]; then retention="$cli_keep"; fi

  source_dir="$(expand_path "$source_dir")"
  backup_dir="$(expand_path "$backup_dir")"
  validate_config
  make_snapshot
}
