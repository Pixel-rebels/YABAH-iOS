---
name: yaba-security-gate
description: >-
  Mandatory security audit gate for every code change, feature update, or bug fix in YABAH-iOS.
  Evaluates git diff against OWASP Mobile/API Top 10, MITRE F3 financial fraud controls, and
  mukul975/Anthropic-Cybersecurity-Skills methodologies covering secrets, auth/Keychain, input
  validation, client-side financial logic, iOS safety/performance, YabaCaptain uploads, and CI/CD.
---

# Yaba Security Gate (YABAH-iOS)

Perform a mandatory security audit on every code addition, modification, refactor, or fix in `YABAH-iOS` (`Apps/YabaPassenger`, `Apps/YabaCaptain`, `Packages/YabaCore`, and `.github/workflows/*.yml`) before completing the task.

This gate combines **OWASP Mobile Top 10**, **OWASP API Security Top 10**, **MITRE F3 (Fight Fraud)**, and structured security audit methodologies from [`mukul975/Anthropic-Cybersecurity-Skills`](https://github.com/mukul975/Anthropic-Cybersecurity-Skills).

## When to Run

- Always run against `git diff` (and newly created files) before finishing any task that creates, edits, refactors, or reviews code or CI/CD workflows.
- Escalate to a deep security audit referencing `mukul975/Anthropic-Cybersecurity-Skills` patterns when changes touch authentication, `KeychainManager`, payments/wallets/pricing, deep links, PostgREST queries, file uploads, or release workflows.

## Audit Checklist

### 1. Secrets, Credentials, and Environment Routing
- Scan `git diff` and new files for leaked secrets, API keys, tokens, or signing materials (Mapbox tokens, Firebase keys/configs, `.p12` certificates/passwords, Supabase service keys, or hardcoded dev tokens).
- Ensure `.prod` configurations and release builds fail closed—never allow `.prod` to fall back or route to `api-dev.yaba.taxi` or development credentials.
- Confirm `.gitignore` and xcconfig templates keep real secrets out of version control.

### 2. Authentication and Session Management (OWASP Mobile M3 / API2)
- Restrict `taxi-dev-auth`, `devQuickEnabled`, and any mock/quick-login helpers strictly inside `#if DEBUG` blocks so they are unreachable in release builds.
- Never persist a session, access token, or refresh token into `KeychainManager` before real server-side OTP verification succeeds.
- Verify expired or revoked tokens are cleared/rejected rather than silently reused, and never leak PII or ban reasons before authentication completes.

### 3. Input Validation and Injection Prevention (OWASP Mobile M4 / API8)
- Validate Iraqi phone numbers strictly against `^\+9647[3-9][0-9]{8}$` before issuing auth/API requests.
- Validate UUIDs strictly for deep links, route parameters, and PostgREST query filters before constructing requests.
- Use `URLComponents` / parameterized query builders rather than raw string interpolation for URLs or PostgREST filters.

### 4. Financial and Business Logic Integrity (MITRE F3)
- Prohibit client-side financial calculations in production: never trust or rely on client-computed trip prices, fares, discounts, promo codes, or wallet balances.
- Enforce server-side calculation and authorization for all pricing, discounts, wallet deductions, and payment method selections.
- Reject client-side fallback discounts, hardcoded prices, simulated ride/payment matches, or mismatched payment method overrides in release paths.

### 5. iOS Platform Safety, Privacy, and Performance (OWASP Mobile M7 / M9)
- Avoid unsafe force unwraps (`!`) and `fatalError(...)` in production code paths; handle optionals and errors gracefully.
- Prohibit sensitive `print(...)` / `NSLog(...)` statements (tokens, OTPs, phone numbers, PII, financial payloads, headers) in release builds.
- Prevent Main Thread blocking (synchronous network/disk/crypto/heavy I/O on `@MainActor` or main queue) that can trigger iOS watchdog crashes (`0x8badf00d`).

### 6. Document Upload Security in `YabaCaptain`
- Enforce strict client- and server-aligned validation of file type (allowed extensions/MIME/content types) and maximum file size before uploading captain documents.
- Enforce strict user/applicant permission isolation so uploaded or cached documents cannot be accessed across accounts.
- Avoid persisting sensitive identity/vehicle documents in world-readable or uncleaned temporary caches.

### 7. CI/CD Workflow Hardening (`.github/workflows/*.yml`)
- Enforce least-privilege GitHub token scope (`permissions: contents: read` at workflow or job level).
- Never print secrets (`echo`, `set -x`, verbose curl/xcodebuild logs) or pass raw secrets where runner logs can expose them.
- Require an `if: always()` cleanup step to delete temporary `.p12` certificates, provisioning profiles, keychains, and sensitive build artifacts after every run.

## Remediation & Reporting

1. **Fix immediately:** Remediate every violation found in modified/added code before finishing the task.
2. **Report concisely:** End every task response with a short security gate summary using this exact structure:
   - `Passed:` checks verified with no issues
   - `Fixed:` violations found and corrected during the audit (or `None` if clean)

## Gotchas
- Scope routine checks to `git diff` and new files first so reviews stay fast and focused on introduced risk; do not leave unfixed regressions in modified lines.
- Client-side UI hiding is never an access control—verify server-side enforcement for every sensitive state transition.
- When a network call fails or is loading, fail closed rather than substituting mock OTP verification, default balances, or dev endpoints.
