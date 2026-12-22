# macsafe Backup

`macsafe.sh` creates timestamped, incremental snapshots of configured directories
inside an encrypted macOS disk image. Each snapshot is a browsable view of the
configured source directories, subject to the configured size and exclusion
filters. Unchanged files are hard-linked to the previous snapshot, so they do
not use additional file data space; changed files are copied, and older
versions remain available in their earlier snapshots.

Snapshots are stored under `snapshots/YYYY-MM-DD_HHMMSS/` in the mounted image.
The `snapshots/latest` symlink points to the newest successful snapshot. Source
paths are preserved in the snapshot tree, so an absolute source such as
`/Users/alex/Documents` appears beneath `Users/alex/Documents`.

## Requirements

- macOS, with `zsh`, `hdiutil`, `security`, and `rsync` available
- A macOS Keychain entry for the encrypted image password (created by
  `init_macsafe.sh`)

## Setup and use

1. Edit `vars.sh` to set the image location and other options.
2. Configure the directories to back up in `macsafe_sources.conf`. Use
   `macsafe_sources.conf_example` as a starting point.
3. Optionally configure rsync exclusions in a file such as
   `macsafe_excludes.conf`, using `macsafe_excludes.conf_example` as a guide.
4. Create the encrypted sparse image and save its password in the Keychain:

   ```sh
   zsh ./init_macsafe.sh
   ```

   The script prompts for the password twice. It refuses to overwrite an image
   that already exists at `VAULT_PATH`.
5. Run a backup:

   ```sh
   zsh ./macsafe.sh
   ```

The backup script retrieves the password from the Keychain, mounts the image
if it is not already mounted, writes a new snapshot, then attempts to detach the
image. It logs to `LOG_FILE` and also prints progress to the console. If rsync
fails, the incomplete snapshot is removed and the run exits with an error.
Detach failures are logged.

Before launching rsync, the script raises a soft open-file limit below 4096 to
4096, or to the hard limit if that is lower. Higher existing soft limits are
preserved. The log reports failures to raise the limit and hard limits below
4096; those limits may need to be changed in the environment launching the
backup.

## Configuration (`vars.sh`)

| Option | Description |
| --- | --- |
| `PREFIX` | Optional prefix for the default backup directory, image name, volume name, Keychain identifiers, and log file. Leave empty for the standard names. Use a distinct prefix to keep a separate setup isolated. |
| `BACKUP_DIR` | Directory containing the disk image. Defaults to `$HOME/${PREFIX}backups`. |
| `VAULT_PATH` | Path to the encrypted sparse image. Defaults to `$BACKUP_DIR/${PREFIX}macsafe.sparseimage`. |
| `VAULT_SIZE` | Maximum image capacity passed to `hdiutil create` during setup, for example `10g`. Applies when creating the image; changing it does not resize an existing image. |
| `VOLUME_NAME` | Name of the mounted volume. |
| `MOUNT_POINT` | Expected mount path; defaults to `/Volumes/$VOLUME_NAME`. |
| `KEYCHAIN_ACCOUNT` | Keychain account used to find or store the image password. |
| `KEYCHAIN_SERVICE` | Keychain service used to find or store the image password. |
| `SOURCES_FILE` | File listing source directories, one path per line. Defaults to `macsafe_sources.conf` next to the scripts. |
| `MAX_FILE_SIZE` | Optional rsync size limit for files included in a snapshot, for example `500M` or `2G`. Empty means no size limit. |
| `EXCLUDE_FILE` | Optional rsync exclude-pattern file. Empty disables exclusions. A configured file must exist and be readable. |
| `KEEP_SNAPSHOTS` | Number of timestamped snapshots to retain after a successful run. `0` keeps them all. |
| `LOG_FILE` | Backup log path. Defaults to `$HOME/${PREFIX}macsafe.log`. |

`vars.sh` is sourced by both scripts, so keep the image, volume, and Keychain
settings consistent between setup and backup.

## Source list and filters

The source list supports one directory path per line. Blank lines and lines
starting with `#` are ignored, `~` expands to the home directory, and paths
containing spaces do not need escaping. Nonexistent directories are warned
about and skipped; the run fails if no valid source directories remain.

Exclusion patterns follow rsync's `--exclude-from` syntax. See
`macsafe_excludes.conf_example` for examples, including excluding directory
names at any depth and excluding a specific absolute path. Exclusion patterns
are not shell-expanded.

## Retention and restore

Retention runs only after a successful snapshot. The newest
`KEEP_SNAPSHOTS` timestamped snapshot directories are retained; `latest` is a
symlink and is not counted as a snapshot. Older snapshot directories are
deleted.

To restore data, browse the desired timestamped snapshot in the mounted image
and copy the required files or directories to the destination. Each snapshot
contains the source directory paths described above.

## Release Notes

- Version 1.2, 2026-12-09 fixed: Too many open files
- Version 1.1, 2026 Nov: 
  - configure maximum file size
  - configure directory exclusions
- Version 1.0, 2026 Nov: Initial release
