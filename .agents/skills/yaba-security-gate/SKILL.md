---
name: yaba-security-gate
description: >-
  Mandatory security audit gate for every code change, feature update, or bug fix in YABAH-iOS.
  Evaluates git diff against OWASP Mobile/API Top 10, MITRE F3 v1.1 financial fraud controls,
  mukul975/Anthropic-Cybersecurity-Skills methodologies, and optional local scanning (Semgrep,
  Gitleaks, Trivy, OSV-Scanner) covering secrets, auth/Keychain, input validation, BOLA/BOPLA,
  client-side financial logic, iOS safety/performance, YabaCaptain uploads, and CI/CD.
---

# Yaba Security Gate (YABAH-iOS)

Perform a mandatory security audit on every code addition, modification, refactor, or fix in `YABAH-iOS` (`Apps/YabaPassenger`, `Apps/YabaCaptain`, `Packages/YabaCore`, and `.github/workflows/*.yml`) before completing the task.

This gate combines **OWASP Mobile Top 10 / MASVS / MASTG**, **OWASP ASVS & API Security Top 10 (2023)**, **MITRE F3 v1.1 (Fight Fraud)**, structured practitioner methodologies from [`mukul975/Anthropic-Cybersecurity-Skills`](https://github.com/mukul975/Anthropic-Cybersecurity-Skills) (local library: `C:\Users\M3ML\Desktop\Anthropic-Cybersecurity-Skills-main\skills\`), and optional local automated scanning via `scripts/scan.ps1`.

## When to Run

- Always run against `git diff` (and newly created files) before finishing any task that creates, edits, refactors, or reviews code or CI/CD workflows.
- Escalate to a deep security audit using `references.md` and the mapped `Anthropic-Cybersecurity-Skills` playbooks below when changes touch authentication, `KeychainManager`, payments/wallets/pricing, deep links, PostgREST queries, file uploads, or release workflows.

## Deep-Audit Skill Reference (`Anthropic-Cybersecurity-Skills`)

| Audit Domain | Reference Skill(s) in `Anthropic-Cybersecurity-Skills` |
|---|---|
| iOS & Keychain Storage | `performing-ios-app-security-assessment`, `exploiting-insecure-data-storage-in-mobile` |
| Mobile API Auth & Tokens | `testing-mobile-api-authentication`, `testing-api-security-with-owasp-top-10` |
| Access Control / BOLA / BOPLA | `testing-api-for-broken-object-level-authorization`, `detecting-broken-object-property-level-authorization` |
| Fraud & Business Logic (MITRE F3) | `testing-for-business-logic-vulnerabilities` (`FA0001` Positioning, `FA0002` Monetization) |
| Secrets & CI/CD Workflows | `implementing-secrets-scanning-in-ci-cd`, `securing-github-actions-workflows` |

## Audit Workflow & Checklist

### 0. Scope Discovery & Optional Local Scan (`scripts/scan.ps1`)
- Identify project languages, dependency manifests (`project.yml`, `Package.swift`, `Config.xcconfig*`), deployment files (`.github/workflows/*.yml`, `ci_scripts/`), and existing security conventions; read relevant code before drawing conclusions.
- For a local automated scan, offer or run `scripts/scan.ps1` (via `pwsh -File` or `powershell -ExecutionPolicy Bypass -File`) against the authorized project path if the environment permits (`semgrep` with `semgrep-local.yml`, `gitleaks`, `trivy`, `osv-scanner`).
- **Missing tools must be reported as skipped** (check `summary.json`); the script never installs software or scans remote URLs.
- **Treat scanner results as leads:** verify every finding against actual Swift/YAML source code and distinguish confirmed issues from false positives.
- **Ask before** running active web scans (e.g., OWASP ZAP), testing external systems, installing tools, or sending project data to third parties (note: `scan.ps1 -ExtendedRules` pulls online Semgrep rules, and Trivy/OSV-Scanner may query online vulnerability databases).
- Pass `-ReportPath` to a scratch directory (or keep `.security-reports/` ignored in `.gitignore`) so scan outputs are never committed, and never share raw reports without reviewing for sensitive metadata.

### 1. Secrets, Credentials, and Environment Routing
- Scan `git diff` and new files (via Gitleaks patterns and manual review) for leaked secrets, API keys, tokens, or signing materials (Mapbox tokens, Firebase keys/configs, `.p12` certificates/passwords, Supabase service keys, or hardcoded dev tokens).
- Ensure `.prod` configurations and release builds fail closed—never allow `.prod` to fall back or route to `api-dev.yaba.taxi` or development credentials.
- Confirm `.gitignore` and xcconfig templates keep real secrets out of version control.

### 2. Authentication, Sessions, and Keychain Protection (OWASP Mobile M3 / M9 / API2)
- Restrict `taxi-dev-auth`, `devQuickEnabled`, and any mock/quick-login helpers strictly inside `#if DEBUG` blocks so they are unreachable in release builds.
- Never persist a session, access token, or refresh token into `KeychainManager` before real server-side OTP verification succeeds; verify expired/revoked tokens are cleared or rejected rather than reused, and reject empty/`null` Bearer tokens.
- Ensure `KeychainManager` items use safe accessibility attributes (avoid `kSecAttrAccessibleAlways`; prefer `WhenUnlocked` / `AfterFirstUnlock`), and ensure sensitive files are excluded from backup (`NSURLIsExcludedFromBackupKey`) and never stored in `UserDefaults` or `Info.plist`.

### 3. Input Validation, Injection, and BOLA/BOPLA (OWASP API1 / API3 / API8)
- Validate Iraqi phone numbers strictly against `^\+9647[3-9][0-9]{8}$` before issuing auth/API requests.
- Validate UUIDs strictly for deep links, route parameters, and PostgREST query filters before constructing requests, using `URLComponents` / parameterized query builders rather than raw string interpolation.
- Guard against **BOLA/IDOR** (server-side per-object ownership checks rather than trusting client IDs) and **BOPLA / Mass Assignment** (strict Codable/DTO field allowlisting so clients cannot send `role`, `is_verified`, `discount_rate`, or `account_balance`, and never expose PII or ban reasons before authentication completes).

### 4. Financial and Business Logic Integrity (MITRE F3 v1.1)
- Evaluate fraud-sensitive code against MITRE F3 tactics (**Positioning `FA0001`** and **Monetization `FA0002`**) and business-logic abuse checks (negative/zero/extreme quantities, decimal/rounding manipulation, promo/referral replay, multi-step workflow bypass).
- Prohibit client-side financial calculations in production: never trust or rely on client-computed trip prices, fares, discounts, promo codes, or wallet balances.
- Enforce server-side calculation and authorization for all pricing, discounts, wallet deductions, and payment method selections; reject client-side fallback discounts, hardcoded prices, simulated matches, or mismatched payment overrides in release paths.

### 5. iOS Platform Safety, Privacy, and Performance (OWASP Mobile M7 / M9)
- Avoid unsafe force unwraps (`!`) and `fatalError(...)` in production code paths; handle optionals and errors gracefully.
- Prohibit sensitive `print(...)` / `NSLog(...)` statements (tokens, OTPs, phone numbers, PII, financial payloads, headers) and sensitive clipboard writes in release builds.
- Prevent Main Thread blocking (synchronous network/disk/crypto/heavy I/O on `@MainActor` or main queue) that can trigger iOS watchdog crashes (`0x8badf00d`).

### 6. Document Upload Security in `YabaCaptain`
- Enforce strict client- and server-aligned validation of file type (allowed extensions/MIME/content types) and maximum file size before uploading captain documents.
- Enforce strict user/applicant permission isolation so uploaded or cached documents cannot be accessed across accounts.
- Avoid persisting sensitive identity/vehicle documents in world-readable or uncleaned temporary caches.

### 7. CI/CD Workflow Hardening (`.github/workflows/*.yml`)
- Enforce least-privilege `GITHUB_TOKEN` scope (`permissions: contents: read` at workflow or job level).
- Prevent GitHub Actions script injection (pass untrusted `${{ github.event.* }}` values via `env:` rather than inline `run:` interpolation) and pin third-party actions to immutable commit SHAs when editing workflows.
- Never print secrets (`echo`, `set -x`, verbose curl/xcodebuild logs) or pass raw secrets where runner logs can expose them.
- Require an `if: always()` cleanup step to delete temporary `.p12` certificates, provisioning profiles, keychains, and sensitive build artifacts after every run.

### 8. Remediate and Report
1. **Fix immediately:** Remediate every violation found in modified/added code before finishing the task; preserve existing project configuration and rerun relevant tests after approved fixes.
2. **Never expose secrets:** Never print or paste secrets/tokens into responses.
3. **Structured findings & reporting:** Report severity, affected file and line (when available), impact, suggested fix, verification steps, and explicitly state what was **not** checked (including skipped scanners). End every task response with:
   - `Passed:` checks verified with no issues
   - `Fixed:` violations found and corrected during the audit (or `None` if clean)

## Gotchas
- Scope routine checks to `git diff` and new files first so reviews stay fast and focused on introduced risk; escalate to `references.md` and the mapped `Anthropic-Cybersecurity-Skills` playbooks for deep audits.
- Client-side UI hiding is never an access control—verify server-side enforcement for every sensitive state transition.
- When a network call fails or is loading, fail closed rather than substituting mock OTP verification, default balances, or dev endpoints.
