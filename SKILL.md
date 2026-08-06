---
name: git-archive-restore
description: Restore browsable source code from an archived git repository — a tar.gz/zip containing only a .git directory, a bare repo, or a repo with a wiped working tree. Use when the user hands over a *-git.tar.gz, a .git backup, or a bare *.git folder and asks to recover, restore, extract, unpack, or "get the source code back", or to package the recovered code as a zip.
---

# Restoring source code from a git archive

An archive that looks empty usually isn't. If it contains a `.git` directory (or a
bare repo), every file is present inside `.git/objects` — the working tree just
hasn't been checked out. Never try to reconstruct files by hand; let git do it.

## Procedure

### 1. Inspect before extracting

```bash
tar tzf ARCHIVE.tar.gz | head -30     # or: unzip -l ARCHIVE.zip | head -30
```

Classify what you're looking at:

| What you see | Type | Restore with |
|---|---|---|
| `.git/` plus normal files | working tree | `git checkout .` |
| **only** `.git/` entries | git dir, no working tree | `git checkout .` after extraction |
| `HEAD`, `objects/`, `refs/` at top level (often `foo.git/`) | bare repo | `git clone foo.git foo` |
| no git metadata at all | plain archive | just extract; stop here |

### 2. Run the script

`scripts/restore.sh` handles all of the above, plus multi-branch export and
zipping. Prefer it over ad-hoc commands.

```bash
bash scripts/restore.sh ARCHIVE.tar.gz                    # checkout + src zip + manifest
bash scripts/restore.sh ARCHIVE.tar.gz --list             # inspect only: refs, branches, log
bash scripts/restore.sh ARCHIVE.tar.gz -o OUTDIR          # choose output directory
bash scripts/restore.sh ARCHIVE.tar.gz -r rfp-mvp         # check out a specific branch/tag/sha
bash scripts/restore.sh ARCHIVE.tar.gz --all-branches     # one folder per branch, for diffing
bash scripts/restore.sh ARCHIVE.tar.gz --keep-git         # keep history in the checkout
bash scripts/restore.sh ARCHIVE.tar.gz --no-zip           # skip the zip
```

Accepts `.tar.gz`, `.tgz`, `.tar`, `.tar.bz2`, `.tar.xz`, `.zip`, or a directory.
Exit code 2 means no git repository was found in the input.

Output layout:

```
<name>-restored/
  <name>/                  clean working tree (no .git unless --keep-git)
  <name>-src.zip           source zip, files nested under <name>/
  RESTORE-MANIFEST.md      ref, sha, file count, branches, recent log, layout
  branches/<branch>/       only with --all-branches
```

### 3. Equivalent manual commands

If the script can't be used:

```bash
# git dir only
mkdir proj && tar xzf ARCHIVE.tar.gz -C proj && cd proj && git checkout .

# bare repo
tar xzf ARCHIVE.tar.gz && git clone proj.git proj

# clean source zip, no .git, everything nested under proj/
git -C proj archive --format=zip --prefix=proj/ -o proj-src.zip HEAD
```

## Notes that matter

- **`git archive`, not `zip -r`.** It exports exactly what's tracked at a commit,
  so `.gitignore`d junk and `.git` itself never leak into the deliverable.
- **Permission noise.** On mounted/exFAT-style volumes every file looks modified
  after checkout. That's mode 644→755, not content. `git config core.fileMode false`
  silences it. Confirm with `git diff --stat` — 0 insertions, 0 deletions means clean.
- **Don't lose branches.** Cloning gives you only HEAD locally. The script recreates
  each branch; if working by hand, check `git branch -a` and `git tag` before you
  hand anything over, and mention what else is in there.
- **Corrupt archive.** If clone fails, run `git --git-dir=.../.git fsck`. Recover
  what's reachable with `git fsck --lost-found` rather than declaring it dead.
- **Untracked and ignored files are gone.** A `.git`-only archive contains committed
  history only — no `.env`, no `node_modules`, no uncommitted edits. Say so.

## Reporting back

State the restored ref and short sha, the file count, the other branches and tags
found, and the detected stack plus its run command (e.g. `pnpm install && pnpm dev`
when you see `pnpm-lock.yaml` and `vite.config.ts`). Then share the zip.
