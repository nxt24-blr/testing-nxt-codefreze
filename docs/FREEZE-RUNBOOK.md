# NXT24 Code Freeze Runbook

Org `nxt24-blr`, repo `testing-nxt-codefreze`. Only `nxt24bengalurucrew` may run the freeze manually.
Real cutoff: `2026-12-11T10:00:00+05:30` (cron `30 4 11 12 *` = 04:30 UTC).

## 1. GitHub settings (configure manually)

### Settings > Actions > General
- Workflow permissions: **Read repository contents and packages permissions** (read-only).
- Allow only needed actions (allow actions created by GitHub, or restrict to `actions/checkout`).

### Environment `nxt24-freeze`
- Deployment branches: **selected branches = `main` only**.
- Secret `FREEZE_PUSH_TOKEN`: fine-grained PAT created while logged in as `nxt24bengalurucrew`.
  - Repository access: this repo only.
  - Permissions: Contents = Read and write.
  - Expiry: just after the event.
- **No required reviewers** (they would block the 10:00 run).

### Repository variable `FREEZE_CUTOFF`
- Testing: `2026-12-11T09:00:00+05:30`.
- Real run: delete the variable, or set `2026-12-11T10:00:00+05:30`.

### Branch ruleset on `main`
- Require a pull request; require code-owner review (CODEOWNERS is in `.github/CODEOWNERS`).
- Block force pushes; restrict deletions.
- Bypass list: only `nxt24bengalurucrew` (needed so the freeze push can land on `main`).
- **Verify:** rulesets/branch protection on private repos may need a paid plan. Check that the ruleset is actually enforced on this repo.

### People and accounts
- Team members get **Write or Read** only, never Maintain/Admin.
- Org base permission: "No permission" or "Read".
- Enable 2FA on `nxt24bengalurucrew`. Keep its credentials with you only.

## 2. Guardrail test checklist
- [ ] A direct push to `main` by a second account is rejected.
- [ ] A PR editing `.github/` cannot merge without code-owner approval.
- [ ] The second account's manual run and re-run show the job **skipped**.
- [ ] A workflow edited on another branch cannot read the environment secret (the environment is restricted to `main`).
- [ ] Temporarily set the cron about 10 minutes ahead; confirm the schedule fires. Scheduled runs may start late. Restore the real cron afterwards.
- [ ] Run with `FREEZE_CUTOFF=2026-12-11T09:00:00+05:30` and check that the folder appears on `main`, then run `scripts/verify-freeze.sh 2026-12-11T09:00:00+05:30` on a fresh pull.

## 3. Local use
```
FREEZE_CUTOFF=2026-12-11T10:00:00+05:30 ACTOR=$(whoami) EVENT=local bash scripts/freeze.sh
bash scripts/verify-freeze.sh 2026-12-11T10:00:00+05:30
```
Run on an up-to-date `main`. The script reads commits only, never the working tree.

## 4. If the 10:00 run is late or fails
1. Actions > NXT24 Code Freeze > **Run workflow** on `main`, signed in as `nxt24bengalurucrew`.
   The cutoff is pinned, so a late run still captures the 10:00 state.
2. Fallback: on `main` pulled up to date, run `scripts/freeze.sh` locally with the real cutoff.
   Then commit `nxt24-final-submission-version-0/` with the crew account and push it.
   Use the message `chore: NXT24 code freeze snapshot [skip ci]`.
