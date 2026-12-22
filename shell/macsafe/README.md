# macsafe Backup

`macsafe.sh` creates timestamped, incremental snapshots of configured directories
inside an encrypted macOS disk image. Each snapshot is a browsable view of the
configured source directories, subject to the configured size and exclusion
filters. Unchanged files are hard-linked to the previous snapshot, so they do
not use additional file data space; changed files are copied, and older
versions remain available in their earlier snapshots.

Optionally, named profiles divide sources into independent groups, each with
its own image, snapshots, Keychain entry, and retention. Without profiles, the
existing single-image configuration and commands remain unchanged.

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
In profile mode, a detach failure also makes the profile and overall run fail.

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
| `PROFILES` | Array of profile names; empty preserves the original single-image mode. |

`vars.sh` is sourced by both scripts, so keep the image, volume, and Keychain
settings consistent between setup and backup.

## Independent backup profiles

Profiles are opt-in. For example, in `vars.sh` set:

```zsh
PROFILES=(documents development)

configure_profile() {
    case "$1" in
        documents) KEEP_SNAPSHOTS=14 ;;
        development) MAX_FILE_SIZE="500M" ;;
    esac
}
```

Use only letters, digits, `_` and `-` in profile names. Create
`macsafe_sources_documents.conf` and `macsafe_sources_development.conf` next
to the scripts, each listing the directories for that group. Use
`macsafe_sources.conf_example` as a template. Avoid assigning the same data
to multiple profiles unless duplicate backups are intended. Profile source
files are ignored by Git, like the original source list.

With the default prefix, `documents` uses:

| Setting | Default |
| --- | --- |
| Image | `~/backups/macsafe-documents.sparseimage` |
| Volume / mount point | `Macsafe-documents` / `/Volumes/Macsafe-documents` |
| Keychain account / service | `macsafe_documents_backup` / `MacsafedocumentsVaultPassword` |
| Sources | `macsafe_sources_documents.conf` |

Other profiles follow the same naming scheme. `VAULT_SIZE`, `MAX_FILE_SIZE`,
`EXCLUDE_FILE`, `KEEP_SNAPSHOTS` and `LOG_FILE` inherit their values from
`vars.sh`. `configure_profile` may override these or the image, volume,
mount point, Keychain and source settings for a particular profile. If
overriding `VOLUME_NAME`, also set `MOUNT_POINT`; when overriding
`VAULT_PATH`, use the intended full path. The image paths and mount points
must be distinct across profiles; this is checked before running any profile.
Keychain entries should also be distinct unless sharing credentials is
intentional. The log identifies each profile.

Create each new image separately, then run all profiles or one selected profile:

```sh
zsh ./init_macsafe.sh --profile documents
zsh ./init_macsafe.sh --profile development
zsh ./macsafe.sh                       # all configured profiles
zsh ./macsafe.sh --profile documents   # only documents
```

Initialization requires a profile name and refuses to overwrite an existing
image. A failure in one profile does not prevent subsequent profiles from
running; the overall exit status is nonzero if any profile fails. A profile
refuses to start if its mount point is already occupied; unmount it first.
Each successful run detaches its image, so it can then be transferred.
Do not upload an image if its backup or detach failed.

An existing image is not moved, renamed, resized, or initialized when profiles
are enabled. To keep using it as one profile, override that profile's
`VAULT_PATH`, `VOLUME_NAME`, `MOUNT_POINT`, `KEYCHAIN_ACCOUNT`, and
`KEYCHAIN_SERVICE` with its existing settings, and create its profile source
file. Do not initialize that existing image again. Check the source
assignments before the first run; the image's old snapshots remain intact.
Setting `PROFILES=()` returns to the original single-image mode.

Hardlinks are limited to snapshots within one image. A single source that does
not fit in an image must be divided into subdirectories or filtered groups.
Profile images still have fixed capacity limits; retention runs only after a
successful snapshot, so leave enough free space for the next one.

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
- Version 1.3, 2026-12-22 introducing profiles
- Version 1.2, 2026-12-09 fixed: Too many open files
- Version 1.1, 2026 Nov: 
  - configure maximum file size
  - configure directory exclusions
- Version 1.0, 2026 Nov: Initial release
