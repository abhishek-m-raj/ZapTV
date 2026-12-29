# Release Workflow

Use this workflow when the user asks to **push a release**.

## 1) Confirm the version

- If the user specifies a version, use it.
- Otherwise, suggest version options based on the current `pubspec.yaml` version (patch/minor/major) and also offer a custom version input. Ask the user which one to use before making release changes.

## 2) Update release files

- Update `version:` in `pubspec.yaml` to the chosen version (e.g. `1.3.1`).

## 3) Verify

- Run `flutter analyze` (and any other relevant checks for touched code).
- Fix issues before proceeding.
- Do not claim checks passed unless they were actually run.

## 4) Commit

- Stage only the release-related files (and any required fix files).
- Commit with the exact message format:

```text
chore: bump version to v<version>
```

## 5) Push and tag

- Push the commit(s) to the upstream branch.
- Create an annotated or lightweight tag named `v<version>` on the release commit.
- Push the tag upstream.

Example:

```bash
git push
git tag v<version>
git push origin v<version>
```

## 6) CI monitoring & fix loop (after pushing tag)

- Do **not** stream/fetch full CI logs continuously.
- After pushing the tag, check the release CI run periodically (every ~10 minutes) until it completes.
- Use `gh` to find and inspect the run (prefer failed logs only):

```bash
# find the run for the release commit/tag
gh run list --limit 10 --json databaseId,headSha,status,conclusion,name,event
gh run view <run-id> --json status,conclusion,name,url

# when checking periodically (example)
sleep 600
gh run view <run-id> --json status,conclusion,name,url

# only when failed, fetch failed-step logs
gh run view <run-id> --log-failed
```

- If the run **succeeds**, the release is done.
- If the run **fails**:
  1. Inspect only the failed logs (`gh run view <run-id> --log-failed`).
  2. Try reproducing the failing build locally via CLI **only if the current platform supports that build job** (from `.github/workflows/main.yaml`: Android builds can be attempted on Linux if Android SDK/Java are available). Run the actual build command from the failing CI step (e.g. `flutter build apk --split-per-abi`, `flutter build apk --release`, `flutter build appbundle --release`). If the local build toolchain/deps are missing or it takes too long or the platform doesn't match, skip it and rely on CI logs instead.
  3. Fix the build/CI error locally.
  4. Run relevant checks (`flutter analyze`, etc.) and confirm the fix.
  5. **Reopen/amend the original release chore commit** with the fix (keep the same commit message: `chore: bump version to v<version>`), instead of creating a separate release-fix commit.
  6. Push the amended commit upstream (use `--force-with-lease` only when needed for the amended release commit).
  7. Delete the old local and remote tag, recreate the same `v<version>` tag on the fixed commit, and push it again:

```bash
git tag -d v<version>
git push origin :refs/tags/v<version>
git tag v<version>
git push origin v<version>
```

  8. Repeat the 10-minute check loop until CI passes.

- If the failure is **major/big**, unclear, risky, or requires a non-trivial release decision (e.g. broad refactor, breaking CI infra issue, version/tag strategy change), **stop and ask the user** before making risky changes.

## Notes

- Do not include unrelated working tree changes in the release commit.
- Follow the repo's normal rules (small focused changes, verify before commit).
- Only amend/force-push/retag as part of this explicit release-fix loop for the release commit/tag.
