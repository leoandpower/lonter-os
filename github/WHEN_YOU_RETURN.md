# Lonter OS — read this first

## Status

The complete, validated source is in `/root/lonter-os` (and a copy on
`/sdcard/Download/lonter/`). Static checks pass: bash syntax, both workflows
parse as YAML, the embedded source archive round-trips byte-for-byte.

**I could not push it to GitHub or start the build for you:** this sandbox has
no GitHub account, token, SSH key or `gh` login anywhere. Pushing needs your
authorization. Everything below is pre-wired so it is one step for you.

Building an x86_64 ISO is impossible on this ARM64 phone without emulation;
GitHub's x86_64 runners are the build machine.

---

## Option A — one command (recommended)

Needs one classic GitHub token with scopes **repo** and **workflow**:
<https://github.com/settings/tokens/new?scopes=repo,workflow>

```bash
bash /sdcard/Download/lonter/github-build.sh
# paste the token when asked
```

It will:
1. create `github.com/<you>/lonter-os` (public by default),
2. push the source,
3. wait for the workflow (30–60 min),
4. download the ISO to `/sdcard/Download/` and verify its SHA-256.

Log: `/sdcard/Download/lonter-build.log`

Options (environment variables):

```bash
REPO_NAME=my-lonter VISIBILITY=private bash github-build.sh
FORCE=1 bash github-build.sh        # overwrite an existing repo's main branch
```

---

## Option B — no token, browser only

1. Create an empty public repo at <https://github.com/new>.
2. In the repo: **Add file → Create new file**.
3. Filename: `.github/workflows/lonter-os.yml`
4. Paste the entire contents of
   `/sdcard/Download/lonter/one-file-workflow.yml`
   (it has the whole OS embedded, ~27 KB) and **Commit**.
5. Open **Actions** and wait. When it finishes, open **Releases** and download
   `lonter-os-*.iso`.

The file is large because it is self-contained: one file = whole OS.

---

## Downloading the ISO on a bad connection

Release assets support resume. If the download drops:

```bash
curl -L -C - -o /sdcard/Download/lonter-os.iso <release-url>
```

Re-run the same command until it completes, then check the `.sha256` file next
to it in the release.

---

## Boot it in Limbo X86

| Setting | Value |
|---|---|
| Architecture | x86_64 |
| Machine | pc |
| BIOS | legacy BIOS (not UEFI) |
| CD-ROM | the downloaded ISO |
| RAM | 2048–3072 MB |
| VGA | std |
| Network | user / slirp |

Menu: **Lonter OS 1.0 (Live)** · **Verbose boot log** · **Safe graphics**

Login: `lonter` / `lonter` (autologin, passwordless sudo).

---

## Files in /sdcard/Download/lonter/

| File | Purpose |
|---|---|
| `github-build.sh` | Option A, fully automated |
| `one-file-workflow.yml` | Option B, paste into GitHub |
| `lonter-os-src.tar.gz` | full source archive (backup) |
| `WHEN_YOU_RETURN.md` | this file |
| `SHA256SUMS` | checksums of the above |

---

## What I changed on the phone

- Installed `git` and `python3-yaml` (for packaging/validation).
- Temporarily used the dotsrc Debian mirror for apt; original sources are
  restored afterwards (`/etc/apt/sources.list.d/debian.sources`).
- Created `/sdcard/Download/lonter/`.
- Nothing is running in the background.
