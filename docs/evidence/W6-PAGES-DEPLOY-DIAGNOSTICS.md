# W6 Pages Deploy — Diagnostic Runbook & Error 10000 Explained

**Purpose:** settle the `legallink.pages.dev` deploy blocker with evidence, not guesswork. Mehedi runs the tests in §5 and pastes the **outputs** (never the token) into the team chat/PR; §6 maps every possible result to a diagnosis and a fix.
**Status as of:** 2026-12-21 ~13:00 UTC · **Last failing run:** `deploy-web` #50799814338 (re-run 12:59)
**Owner of the fix:** Mehedi (token) + repo owner (GitHub secrets) · **Re-run/verify:** Lane C (Shafat/opencode)

---

## 1. The error, explained plainly

The GitHub Actions job `deploy-web` does three things: **(1)** build the Flutter web app, **(2)** check the Cloudflare secret formats, **(3)** run `wrangler pages deploy --project-name=legallink`.

Steps (1) and (2) **pass**. Step (3) fails when wrangler calls the Cloudflare API:

```
A request to the Cloudflare API (/accounts/<ACCOUNT>/pages/projects/legallink) failed.
  Authentication error [code: 10000]
  Please ensure it has the correct permissions for this operation.
```

**Cloudflare error 10000 = "Authentication error."** It is returned when an API token:
- is invalid/expired, **or**
- is valid but **lacks the required permission** (`Pages: Edit`) **for the account being queried**, **or**
- is valid but its **Account Resources** don't include that account.

In plain words: *the token presented to Cloudflare is not allowed to touch the Pages projects of the account we're deploying into.* It is **not** a code bug, **not** a build failure, and **not** a wrong project name.

### The two errors we've seen, and why they differ

| Error message | When | What it actually means |
|---|---|---|
| `The Pages project "legallink" does not exist.` | before 12:40 UTC | The token could query the account, but **no project named `legallink` was visible there** — wrong account, or the token had no Pages-read scope (Cloudflare reports out-of-scope resources as "not found" to avoid leaking existence). |
| `Authentication error [code: 10000]` | after 12:40 UTC | Progress: the **account now resolves** (the new `CLOUDFLARE_ACCOUNT_ID` points at the account that should host `legallink`), but the token in `CLOUDFLARE_API_TOKEN` **still lacks Pages permission/scope for that account**. |

---

## 2. Failure timeline (evidence trail)

| Time (UTC) | Event | Result |
|---|---|---|
| Oct 23 | Mehedi created `deploy-web.yml` (#10) + set the original Oct secrets | Pages deploys worked for weeks |
| until 08:33 Dec 21 | deploys with the **old** secrets | ✅ success (last: run 50761113363, 08:33) |
| 09:30 / 09:31 | secrets updated (`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`) | — |
| 10:14 → 12:23 | deploys with the new pair | ❌ `project "legallink" does not exist` |
| 12:39 / 12:40 | `CLOUDFLARE_ACCOUNT_ID` + `CLOUDFLARE_API_TOKEN` updated again | — |
| 12:45 / 12:59 | deploys | ❌ `Authentication error [code: 10000]` |
| 12:44 | `CLOUDFLARE_WORKERS_API_TOKEN` updated | ⚠️ suspicious — see §4 note |

**Conclusion from the trail:** nothing in the repo changed between successes and failures — only the credentials did. The `legallink` Pages project lives in **Mehedi's Cloudflare account** (he created it Oct 23), and the token/secret pair now in GitHub does not carry Pages permission for it.

---

## 3. What we already know (ruled out — do not re-test these)

| Fact | Evidence |
|---|---|
| Flutter **live-auth build works in CI** | build step passes; run reaches the wrangler step (#65 added `--dart-define=USE_SUPABASE_AUTH=true`) |
| Token **value** is well-formed | CI format check passed (≥30 chars, no spaces/quotes/`Bearer` prefix) |
| Target **account resolves** | the API call reaches `/accounts/<id>/pages/projects/legallink` (not a "no such account" error) |
| **Workers lane is healthy** | `deploy-worker` deploys green (09:46, 10:18) with `CLOUDFLARE_WORKERS_API_TOKEN` |
| Project **name** is right | `legallink.pages.dev` serves today → a project named `legallink` exists *somewhere* |

**The only unknown:** does the token sitting in `CLOUDFLARE_API_TOKEN` have **Pages: Edit** for the account that hosts `legallink`, and are all four secrets in their correct slots (§4)?

---

## 4. Secrets map — what goes where (and the current suspicion)

| Secret | Used by | Must contain | Current status |
|---|---|---|---|
| `CLOUDFLARE_API_TOKEN` | **deploy-web (Pages)** | Mehedi's **Pages: Edit** token, scoped to the account hosting `legallink` | ⚠️ last updated 12:40 — the value that produced error 10000 |
| `CLOUDFLARE_PAGES_ACCOUNT_ID` | deploy-web (account override; falls back to `CLOUDFLARE_ACCOUNT_ID`) | **Mehedi's account ID** (the one hosting `legallink`) | ❌ **does not exist yet** |
| `CLOUDFLARE_ACCOUNT_ID` | **deploy-worker (Workers)** | `611aa8ccc4046ff976a72c38b01b230f` (Worker's account) | ⚠️ currently holds Mehedi's account ID (set 12:39) — **Workers deploys will fail until restored** |
| `CLOUDFLARE_WORKERS_API_TOKEN` | deploy-worker | the Workers token for `611aa8…` (the one that worked at 09:45) | ⚠️ updated 12:44 — **suspicion: the new Pages token was pasted here by mistake.** If so, restore the original Workers token (or mint a fresh "Edit Cloudflare Workers" token for `611aa8…`) |

> **Why the slots matter:** `deploy-web` reads `CLOUDFLARE_API_TOKEN` (+ `CLOUDFLARE_PAGES_ACCOUNT_ID`); `deploy-worker` reads `CLOUDFLARE_WORKERS_API_TOKEN` + `CLOUDFLARE_ACCOUNT_ID`. A Pages token in the Workers slot fixes nothing for Pages and breaks Workers.

---

## 5. Diagnostic tests for Mehedi (run in order; stop at the first failure)

> Run these in **your own terminal**. The token stays on your machine — paste only the **outputs** (§8) back to the team. Never paste a token into chat, a PR, or a file.

### Test 1 — Is the token value valid at all?

```powershell
$TOKEN = Read-Host "Paste the Pages token value"
Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/user/tokens/verify" `
  -Headers @{ Authorization = "Bearer $TOKEN" }
```

- ✅ `success: True`, `status: "active"` → token value is valid → continue to Test 2
- ❌ `Invalid access token` / 400 → **the value in GitHub is not this token** (typo, truncation, or wrong paste) → re-copy the exact value Mehedi created

### Test 2 — Which accounts can this token see?

```powershell
Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts" `
  -Headers @{ Authorization = "Bearer $TOKEN" } |
  Select-Object -ExpandProperty result |
  ForEach-Object { "account: $($_.name) [$($_.id)]" }
```

- ✅ The list **includes the account that hosts `legallink`** → note its ID → continue to Test 3
- ❌ That account is **absent** → the token's *Account Resources* don't include it → **recreate the token**: API Tokens → Create Token → **"Edit Cloudflare Pages"** template → Account Resources → Include → *that account* → create → copy value

### Test 3 — Can the token see the `legallink` project? (the exact call CI makes)

```powershell
$ACCOUNT_ID = "<account ID from Test 2 that hosts legallink>"
Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT_ID/pages/projects/legallink" `
  -Headers @{ Authorization = "Bearer $TOKEN" }
```

- ✅ Returns project JSON (`name: legallink`, `subdomain`, …) → **token is fully correct** → go to §4 slot check + §7
- ❌ `Authentication error [code: 10000]` → token lacks **Pages** permission for this account → recreate with the **"Edit Cloudflare Pages"** template (Test 2's account selection)
- ❌ `Resource does not exist` / 404 → **this account does not host `legallink`** → run Test 3b to find the right account

### Test 3b — Where does `legallink` actually live? (if Test 3 says "does not exist")

```powershell
foreach ($id in @("<account id 1>", "<account id 2>")) {   # every account from Test 2
  Write-Host "== account $id =="
  try {
    Invoke-RestMethod -Uri "https://api.cloudflare.com/client/v4/accounts/$id/pages/projects" `
      -Headers @{ Authorization = "Bearer $TOKEN" } |
      Select-Object -ExpandProperty result |
      ForEach-Object { "  project: $($_.name) -> $($_.subdomain).pages.dev" }
  } catch { Write-Host "  (no access: $($_.Exception.Message))" }
}
```

- The account whose listing shows `legallink -> legallink.pages.dev` is the one → use its ID as `$ACCOUNT_ID`/`CLOUDFLARE_PAGES_ACCOUNT_ID`

### Test 4 (optional) — End-to-end mirror of CI

```powershell
$env:CLOUDFLARE_API_TOKEN  = $TOKEN
$env:CLOUDFLARE_ACCOUNT_ID = $ACCOUNT_ID
npx wrangler pages project list        # must list legallink without errors
```

---

## 6. Result → diagnosis → fix matrix

| Test outcome | Diagnosis | Fix | Then |
|---|---|---|---|
| T1 fails | Token value in GitHub ≠ the real token (typo/truncation/wrong paste) | Re-copy the exact value into `CLOUDFLARE_API_TOKEN` | re-run deploy |
| T1 ok, T2 missing the account | Token's Account Resources exclude it | Recreate token ("Edit Cloudflare Pages" template, include that account) | re-test T2/T3 |
| T2 ok, T3 = 10000 | Token lacks Pages permission on that account | Recreate with Pages: Edit (same as above) | re-test T3 |
| T2 ok, T3 = does not exist | Wrong account ID (project lives elsewhere) | Test 3b to locate it; set `CLOUDFLARE_PAGES_ACCOUNT_ID` to the right account | re-test T3 |
| T3 ok | **Token is perfect** — the failure is secret *placement* | Put this value in `CLOUDFLARE_API_TOKEN`; create `CLOUDFLARE_PAGES_ACCOUNT_ID` = that account ID; restore `CLOUDFLARE_ACCOUNT_ID` = `611aa8ccc4046ff976a72c38b01b230f`; fix `CLOUDFLARE_WORKERS_API_TOKEN` if it was overwritten | say "done" → Lane C re-runs |

---

## 7. Target end state & final verification (Lane C)

Once the secrets match §4's "must contain" column and Test 3 returns project JSON:

1. Lane C re-runs the `deploy-web` run on `main` (`gh run rerun 50799814338`).
2. Expected log lines: `Uploaded ... legallink` → `Deployed ... legallink` → smoke test `GET /` → 200 with `flutter_bootstrap.js`.
3. Bundle verification: fetch `https://legallink.pages.dev/main.dart.js` and confirm it now **contains** the hosted-backend strings (`pxfbrapkosgwvplztfxk`, `legallink-llm-gateway-prod`) — proving the **live-auth** build (from #65) is what's serving, not the old demo-mode bundle.
4. Final link confirmed: **https://legallink.pages.dev**

**Workers-lane safety note:** until `CLOUDFLARE_ACCOUNT_ID` is restored to `611aa8ccc4046ff976a72c38b01b230f`, any push touching `edge/worker/**` will fail its deploy (wrong account). No Worker changes are pending, but restore it in the same secret pass.

---

## 8. Report template (paste outputs back — NEVER the token)

```
TEST 1 (token verify):        <success True/False + status>
TEST 2 (accounts visible):    <list of account names + IDs>
TEST 3 (legallink visible):   <project JSON | error code 10000 | does not exist>
TEST 3b (if run):             <which account hosts legallink>
TEST 4 (if run):              <pass/fail>
Secrets updated?              <yes/no — which ones>
```

With those six lines the team can pinpoint the exact broken link in one read — no more deploy re-runs spent on guessing.