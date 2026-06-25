# prompt-backup

Timestamped snapshots of prompt directories with retention pruning. Reads a TOML config, copies the source tree into a timestamped backup directory, then removes older snapshots beyond the configured keep count.

```sh
PROMPT_BACKUP_CONFIG=./config/prompt-backup.toml ./bin/prompt-backup --dry-run
```
