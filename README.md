# prompt-backup

Timestamped snapshots of prompt directories with retention pruning. Reads a TOML config, copies the source tree into a timestamped backup directory, then removes older snapshots beyond the configured keep count.

```sh
PROMPT_BACKUP_CONFIG=./config/prompt-backup.toml ./bin/prompt-backup --dry-run
```

Config lives in `config/prompt-backup.toml`; environment overrides are `PROMPT_BACKUP_SOURCE`, `PROMPT_BACKUP_DEST`, and `PROMPT_BACKUP_KEEP`. Tests: `./tests/run.sh`.

Dry-run reports planned snapshot and prune actions without creating directories.
