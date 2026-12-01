# `ci/` — CI that has to be installed by a human

`build-6gb.yml` builds the 6 GB / 16 GB edition on a Windows runner and uploads
`victory.exe`. It is here, not in `.github/workflows/`, because the GitHub App
that wrote this repository is not allowed to create workflow files:

```
! [remote rejected] ... refusing to allow a GitHub App to create or update
  workflow `.github/workflows/build-6gb.yml` without `workflows` permission
```

That is a sensible guard against a token slipping arbitrary code into CI, so
nothing tries to work around it. It was confirmed twice against `main`'s merge
commit and on a fresh branch, by `git push` **and** by the Contents API — both
403. An automated session therefore cannot turn this repository into one with
CI, and the supported way to get the executable is the one-click builder in
`harness\`:

```
double-click harness\BUILD-6GB.bat  ->  harness\setup\nvidia-6gb\victory.exe
```

This workflow stays for a human with `workflows` permission (or a owner-added
file through the GitHub web editor) who wants the build to happen on a runner
instead of on the laptop. Install it with one copy:

```powershell
mkdir .github\workflows -Force
copy docs\ci\build-6gb.yml .github\workflows\build-6gb.yml
git add .github/workflows/build-6gb.yml
git commit -m "ci: build the 6 GB edition"
```

After that:

- **every push** that touches `build/6gb/**` or `harness/**` rebuilds, so a moved
  anchor or a broken edit fails in minutes instead of after a 40-minute build
  (the `tables` job runs first, on Linux);
- the artifact `victory-6gb-<target>-<run>` holds `victory.exe`,
  `6GB-EDITION.txt` and `budget.txt` — that is the download link;
- pushing a tag `v*` attaches those three files to a **release**, which is the
  link to hand to people who do not build.

Nothing in this repository claims the patch compiles until that job is green: it
runs `harness/build-6gb.ps1` unchanged, the same script a user's `[12]` runs.
