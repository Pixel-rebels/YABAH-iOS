# Repository Guidelines & Mandatory Security Gate

## Mandatory Security Check (`yaba-security-gate`)

On every code modification, addition, refactor, or bug fix in this repository (`Apps/`, `Packages/`, or `.github/workflows/*.yml`):

1. **Run the Security Gate on `git diff`:** Before completing any task, you MUST execute the checks defined in [`.agents/skills/yaba-security-gate/SKILL.md`](.agents/skills/yaba-security-gate/SKILL.md) against the `git diff` and any newly added files.
2. **Deep Security Audit Reference:** When performing deep security reviews (authentication, `KeychainManager`, MITRE F3 financial/pricing logic, `YabaCaptain` document uploads, deep links/PostgREST queries, or CI/CD workflows), use the structured cybersecurity methodologies in `https://github.com/mukul975/Anthropic-Cybersecurity-Skills` alongside OWASP Mobile/API Top 10 and MITRE F3.
3. **Remediate Before Finishing:** Fix any security violations discovered in modified code before concluding the task. Never leave `.prod` pointing to `api-dev.yaba.taxi`, unguarded `taxi-dev-auth` / `devQuickEnabled` outside `#if DEBUG`, premature `KeychainManager` session writes, unsafe `!` / `fatalError` / sensitive logs, main-thread blocks (`0x8badf00d`), or overly permissive CI/CD workflows.
4. **Required End-of-Task Summary:** Always print a concise security summary at the end of every task response showing:
   - `Passed:` Security checks verified with no issues
   - `Fixed:` Violations found and remediated (or `None`)
