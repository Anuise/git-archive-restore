# git-archive-restore

A [Claude](https://claude.com) skill (and a standalone shell script) that recovers
browsable source code from an archived git repository — the kind of `*-git.tar.gz`
that unpacks to nothing but a `.git` directory.

Those archives aren't empty. Every file is sitting in `.git/objects`; the working
tree simply was never checked out. This restores it properly with git instead of
guesswork, and packages the result as a clean source zip.

## Install as a Claude skill

Claude Code / Cowork:

```bash
git clone https://github.com/<you>/git-archive-restore.git ~/.claude/skills/git-archive-restore
```

Claude then picks it up automatically when you hand it a `.git` archive and ask to
restore the source.

## Use the script directly

```bash
bash scripts/restore.sh myproject-git.tar.gz
```

```
==> Unpacking myproject-git.tar.gz
==> Found git dir: .git  (bare=false)
    HEAD     : master
    branches : master phase1 rfp-mvp
    tags     : v1.0
==> Checking out master -> ./myproject-restored/myproject
==> Wrote myproject-src.zip (1.7M)
==> Done.
```

### Options

| Flag | Effect |
|---|---|
| `-o, --outdir DIR` | output directory (default `./<name>-restored`) |
| `-r, --ref REF` | check out a specific branch, tag, or commit |
| `--all-branches` | export every branch to `branches/<name>/` for diffing |
| `--keep-git` | keep `.git` in the checkout |
| `--no-zip` | skip the source zip |
| `--list` | inspect only — print refs, branches, recent log, then exit |

Input may be `.tar.gz`, `.tgz`, `.tar`, `.tar.bz2`, `.tar.xz`, `.zip`, or a directory.

### Output

```
<name>-restored/
  <name>/                clean working tree
  <name>-src.zip         source zip, nested under <name>/
  RESTORE-MANIFEST.md    ref, sha, file count, branches, log, layout
  branches/<branch>/     with --all-branches
```

## What it handles

- archives containing only `.git`
- bare repositories (`foo.git/` with `HEAD`, `objects/`, `refs/`)
- full working trees with a dirty or wiped checkout
- multi-branch repos — branches are recreated locally, not silently dropped
- `core.fileMode` noise on mounted volumes, where every file falsely reads as modified

Exports use `git archive`, so `.gitignore`d files and `.git` itself never end up in
the zip.

## Caveats

A `.git`-only archive holds committed history and nothing else. Untracked files,
ignored files, `.env`, and uncommitted edits were never in there and cannot be
recovered. If the clone fails, the objects may be damaged — try
`git --git-dir=.../.git fsck --lost-found`.

## Requirements

`bash`, `git`, `tar`; `unzip` only for `.zip` input.

## License

MIT — see [LICENSE](LICENSE).
