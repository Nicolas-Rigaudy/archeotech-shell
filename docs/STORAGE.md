# Storage: scan helper and cleanup sources

The Storage panel shows where the space on `/` went and frees it through cleanups
you tick and confirm. Behind it:

- `scripts/storage-scan.py`: a read-only scan (`statvfs`, `du`, `btrfs filesystem df`)
  that prints one JSON object. Only `--run`, which the panel calls after you confirm,
  deletes anything.
- `scripts/storage-sources.json`: the cleanup sources shipped with the shell.
- `Services/System/Storage.qml`: runs the helper and keeps the last result for QML.

## What the helper does

```
storage-scan.py --root                    free space only (instant)
storage-scan.py [--depth N]               free space, cleanup entries, size tree of ~
storage-scan.py --tree PATH [--depth N]   size tree of one folder (Explore drill-down)
```

Options: `--timeout S` (default 25) bounds the whole scan; a scan that runs out of
time reports what it has with `"partial": true`. `--sources FILE` adds a source
file (repeatable). `--no-user-sources` skips your config file. `--mount` picks
another mount point for the free-space figures.

The shell reads free space at startup and every 5 minutes (`--root`). The full
scan runs only when you press Rescan in the panel: one `du` walk of `$HOME`
builds the size tree while, alongside it, each entry's folders are sized
(`du -s`, up to 6 at a time) and each `children` source lists its base.

## Free space and alert levels

`root` holds `size`, `used`, `free`, `free_pct`, `used_pct` and `fstype`. On btrfs,
`free` is the smaller of `df` and btrfs' own estimate. Other fields (the btrfs ones only there):

- `free_pct_exact`, `used_pct_exact`: the same percentages with two decimals. The panel
  and the bar popup show one decimal. `used_pct` (the bar) is rounded to the nearest
  point, `free_pct` is rounded down and only drives the alert level.
- `btrfs_metadata_free`: metadata space left in the allocated chunks.
- `btrfs_unallocated`: device space not yet given to data or metadata.

The bar widget's level uses the same rules as the dotfiles `disk-alert.sh`:

| Level | When |
|---|---|
| warn | free ≤ `storage.warnPct` (default 15) % |
| critical | free ≤ `storage.critPct` (default 8) %, or metadata has under 1 GiB free and less than 1 GiB is unallocated |

Both thresholds are keys in `~/.config/archeotech/config.json`, separate from
the dotfiles `disk-alert.conf`.

## Cleanup sources

A source is one JSON object. The helper reads, in order:

1. `scripts/storage-sources.json` (shipped),
2. `${XDG_CONFIG_HOME:-~/.config}/archeotech/storage-sources.json` (yours),
3. any `--sources` files.

A later source with the same `id` replaces the earlier one completely, and
`{"id": "docker", "disabled": true}` hides a shipped source. Each file is either
`{"sources": [...]}` or a plain list. A bad file or source does not stop the
scan; it shows in the result's `errors`.

### Fields

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | Unique name; a later source with the same id replaces this one |
| `label` | yes | Row title. `{name}`, `{path}` and `{mtime}` are filled from the first path |
| `tier` | yes | `safe` (rebuilt or downloaded again on demand; ticked by default) or `review` (look before deleting; unticked by default) |
| `action` | yes | `remove` (`rm -rf`), `trash` (`gio trash`, recoverable), `command` (run `command`) or `open` (only opens the folder; nothing runs) |
| `path` / `paths` | unless `action` is `command` | Folder(s). `~`, `$VAR` and `${VAR}` expand; a path with an unset variable is skipped; a path that does not exist hides the source |
| `glob` | no | `true`: `path` is a glob pattern. Each match is its own row (id `<id>:<name>`) unless `group` is `true` |
| `command` | for `command` | Shell command. `{path}` runs it once per path; `{paths}` passes them all; neither runs it once |
| `root` | no | `true`: the command needs root (see Privileges) |
| `requires` | no | A program name; the source is hidden when it is not installed |
| `cost` | no | What deleting costs, shown under the row (`{name}`, `{path}`, `{mtime}` fill in) |
| `detail` | no | Second line of the row (default: the path) |
| `detail_command` | no | Shell command whose output is shown first under the row, as `note` (e.g. a snapshot count) |
| `size` | no | `"none"`: do not size it (shown without a size, unticked by default) |
| `files_command` | no | Shell command that lists the files the cleanup would delete (absolute paths, separated by NUL or newlines). The size is then theirs, not the whole folder's. If it fails, the folder's size is shown as "up to" |
| `data_path` | no | Where a `command` source keeps its data. When snapper covers that filesystem, the row warns that recent snapshots may hold the space |
| `journal_keep_bytes` | no | For `journalctl --vacuum-size`: the size is that of the archived files it would delete, oldest first. Files in use count towards the limit but stay |
| `keep_bytes` | no | Bytes the command leaves in place (524288000 for `--vacuum-size=500M`). The size is what exceeds it |
| `upto` | no | `true`: the size is an upper bound (the command keeps part of it) |
| `checked` | no | Override the default tick (a safe row is ticked when it has a size above 0) |
| `children` | no | Size each folder inside `path` instead (`remove` and `trash` only): `{"min_bytes": N, "max": 8, "group": true, "exclude": [paths]}`. `group: false` gives one row per folder. `path` must be `~/.cache`, `~/.local/state` (or inside them) or a folder inside `~/.local/share` |
| `disabled` | no | `true`: hide this id |

### What a size means

`bytes` is the disk space the cleanup gives back, not the size of the files:

- Extents are read with FIEMAP (no root). It reports compressed btrfs extents at
  their unpacked length, so a sample of them is packed again with zstd:1 and the
  ratio applied; the row says `~`.
- Very small files that btrfs stores in its metadata count for nothing: deleting
  them does not raise the free space shown.
- Data that a snapshot, a reflink copy or a hard link outside the cleaned folder
  still uses is not counted. It is reported as `held`, and the row says what holds
  it: "snapshots" when snapper covers that subvolume, else "other files".
  Data shared only between files of the cleaned folder counts as freed, except where
  snapper runs.
- A folder that cannot be sized in time shows no size, never a partial one.
- Where FIEMAP is missing (tmpfs) or a file cannot be read, its allocated blocks
  count instead.
- A cleanup that has nothing to delete shows 0 B and starts unticked.

### What a run reports

Each command is measured on its own: sync, read the free space, run, sync, read
again. btrfs gives deleted space back only at its next commit, hence the syncs. The
row then shows the space that really came back, not the estimate, and the total is
the sum of the rows. When less came back than expected, the row says why:

- held by snapshots (until they expire) or by other files;
- still open in a program, named, until it closes;
- moved to the Trash: nothing is freed until the Trash is emptied, so these rows are
  counted apart from "freed" before and after the run;
- otherwise, that the command kept part of it or other programs wrote meanwhile.

A failed row shows its error. The result also gives the used percentage before and
after with one decimal, and says so when the bar's whole number does not move.

The measure is the change in free space, so another program writing or deleting at
the same moment shifts it.

### Why the percentage can stay put

On 2026-12-27 a cleanup ran and the bar stayed at 92 %. What was checked:

- The bar ran the current code (main at 5ce8bef; its process started after that
  commit was checked out).
- The cleanup deleted: `~/.cache/paru`, `~/.npm` and `~/.cache/uv` were emptied within
  one second of the run page opening (folder times against the shell log).
- Snapshots did not hold it: snapper covers `/`, not `/home`, and FIEMAP finds almost
  no shared data in the home folders sampled.
- One point is 2.3 GB on this 232 GB disk. The bar showed 100 minus the free
  percentage rounded down, so it read 92 for any free space from 18.6 to 20.9 GB.

So the space freed was too small to move a whole number, and nothing on screen said
so. The exact amount was not recorded; the panel now measures and shows it.

### Explore and the whole disk

Explore walks `~` only. `coverage.outside` sizes the readable system folders, and the
line at the top of Explore gives both and the remainder: snapshots, Docker data and
folders only root can read. The remainder is a subtraction, not a measure.

### Safety rules

- Nothing personal is offered. The guard covers `remove` and `trash` sources and
  any `command` that is given the path (`{path}`, `{paths}`). It refuses, and lists
  under `rejected` with the reason:
  - `$HOME` or one of its parents, another user's home, a system folder (`/usr`,
    `/etc`, `/var`, …);
  - an XDG user folder (Documents, Downloads, Pictures, Projects from
    `user-dirs.dirs`, …) or anything inside one;
  - anything in `~/.config`, `~/.ssh`, `~/.gnupg`, `~/.password-store`, `~/.pki`,
    `~/.mozilla` or `~/.local/bin`;
  - `~/.cache`, `~/.local`, `~/.local/share` and `~/.local/state` themselves
    (folders inside them are allowed);
  - a `children` source whose base is not a cache area (see Fields).

  Use `action: "open"` for a personal folder you want listed (the shipped Downloads row).
- A folder is counted once. A path claimed by one source, and any path inside
  it or holding it, is skipped by every later one, and a `children` source skips any folder that holds, or sits inside,
  another source's path (`~/.cache/paru` is not offered as an app cache because
  `paru` owns `~/.cache/paru/clone`).
- The Trash row empties with `rm -rf` on `files`, `info` and `expunged`, never
  `gio trash --empty`: that call makes gvfsd-metadata grow by hundreds of MB on a
  large Trash and freezes GTK apps (see TROUBLESHOOTING in archeotech-dotfiles).
- Each entry carries the exact `commands`; paths are shell-quoted (also in a
  `detail_command`, which runs during the scan). The panel shows the commands
  before anything runs.

### Privileges

Entries with `"root": true` (pacman cache, journal, snapper) run as root. The panel
runs all root commands of one cleanup in a single `pkexec sh -c '…'` call, so you
answer one polkit prompt per cleanup, never a terminal `sudo`. User commands run
as you.

### Example: your own sources

`~/.config/archeotech/storage-sources.json`:

```json
{
  "sources": [
    {
      "id": "old-backup",
      "label": "Old backup {name}",
      "path": "~/arch-backup-*",
      "glob": true,
      "tier": "review",
      "action": "trash",
      "cost": "Copied on {mtime}; it goes to the Trash"
    },
    {"id": "docker", "disabled": true}
  ]
}
```

Rescan in the panel to see them; no shell change or reload is needed.

## Output reference

```
{ "version": 1, "generated": "2026-11-24T10:00:00", "elapsed": 4.3, "partial": false,
  "root": { … },
  "entries": [ { "id", "source", "label", "detail", "cost", "tier", "action", "root",
                 "bytes" (null = unknown), "approx", "upto", "held", "held_by",
                 "note", "snapshotted",
                 "paths", "commands",
                 "checked", "user" } ],
  "rejected": [ { "id", "path", "reason" } ],
  "errors": [ "…" ],
  "coverage": { "outside": [ { "path", "bytes", "complete" } ] },
  "tree": { "name", "path", "bytes", "kind", "tier"?, "children"?, "complete" } }
```

Tree nodes: `kind` is `dir`, `file` (the top folder's own largest files), `more`
(the folders past the kept ones, one box), or `files` (the loose files of a
folder). `tier` colours the size map: `safe` or `review` for a source's folder,
`personal` for a user folder. Each folder keeps 24, 12, then 8 children per level.
