# ZoomRecovery

A macOS utility that resolves Zoom Error 1132 and related sign-in issues by safely cleaning user-scoped Zoom state.

## What It Does

`zoomrecovery` performs a targeted cleanup of Zoom artifacts in your user profile, including:

- Zoom app support files, caches, preferences, logs, and saved state
- optional cleanup of Zoom-related login keychain items
- graceful process termination plus forced stop of remaining Zoom bundle processes
- optional relaunch of Zoom when cleanup is complete

By default, cleanup is conservative and reversible: removed files are backed up to a timestamped directory under `/tmp`.

## Usage

```bash
./zoomrecovery [--dry-run] [--yes] [--keep-keychain] [--no-relaunch] [--no-backup] [--verbose]
```

### Common commands

```bash
# Preview actions without making any changes
./zoomrecovery --dry-run --verbose

# Run non-interactively with backups (recommended automation mode)
./zoomrecovery --yes

# Skip keychain and app relaunch
./zoomrecovery --yes --keep-keychain --no-relaunch
```

### Flags

- `--dry-run`: show actions but do not modify files
- `-y`, `--yes`: skip interactive confirmation
- `--keep-keychain`: do not remove Zoom entries from login keychain
- `--no-relaunch`: do not open Zoom after cleanup
- `--no-backup`: skip backup of removed files
- `-v`, `--verbose`: enable debug logs
- `-h`, `--help`: show help

## Safety model

The script includes several guardrails:

- **macOS-only preflight**: exits on non-Darwin systems
- **non-root enforcement**: must run as the affected user account
- **path protection**: refuses to remove protected directories such as `$HOME` or `$HOME/Library`
- **home-scope constraint**: refuses deletion of paths outside the current user's home directory
- **error traps**: exits with explicit failure codes and logs detailed context

## Development setup

This repository is a single Bash script with no package dependencies.

### Validate behavior on Linux (dev harness)

Because production behavior is macOS-only, Linux development uses a harness with a mocked Darwin environment:

```bash
./scripts/dev-harness.sh /opt/cursor/artifacts/zoomrecovery_dev_harness.log
```

Harness validation checks:

- `zoomrecovery --help` exits successfully
- main run exits successfully using `--yes --no-backup --keep-keychain --no-relaunch`
- expected fixture Zoom paths are removed
- script-generated run log file exists

## Exit codes

- `0`: success
- `1`: unsupported platform
- `2`: user aborted or interrupted
- `3`: preflight / argument validation failure
- `4`: cleanup step failure

## License

MIT License. See `LICENSE` for details.