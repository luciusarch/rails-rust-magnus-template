# RR-001 Evidence Manifest

## Revision & Artifact Lineage

| Item | Reference |
|---|---|
| Repository | `https://github.com/luciusarch/rails-rust-magnus-template` |
| Baseline Commit (`main`) | `3e4e55a70bf59b3c29eeb4037634021c6685223c` |
| Feature Branch | `feat/rr-001-foundation-hardening` |
| GitHub Issue | `https://github.com/luciusarch/rails-rust-magnus-template/issues/3` |
| Draft Pull Request | `https://github.com/luciusarch/rails-rust-magnus-template/pull/4` |
| Dependabot PRs Preserved | `#1` (`actions/checkout` 4 -> 7, OPEN), `#2` (`image_processing` 1.14.0 -> 2.3.0, OPEN) |
| Validated Source Commit SHA | `37598cb80da37c8a0076243edc92f5ea138d3ed4` |
| CI Run on Validated Source | `https://github.com/luciusarch/rails-rust-magnus-template/actions/runs/48350728274` (`completed / success`, `1m40s`, `be324be`) |

> **Note on Commit Ordering (Non-Circularity):** All code, dependencies, Active Storage compatibility fixes, deterministic overflow regression tests, CI gates, and engineering documentation/ADRs were finalized and validated locally in Ubuntu WSL at `validated_source_sha` (`37598cb80da37c8a0076243edc92f5ea138d3ed4`). This evidence commit records the observed results against `37598cb80da37c8a0076243edc92f5ea138d3ed4` without self-referential commit hashes, and GitHub Actions CI is verified on the final pushed PR `HEAD` commit.

## Evidence Inventory

| File | Purpose |
|---|---|
| `docs/evidence/rr-001/baseline.md` | Verified baseline state, initial public API, baseline/interrupted check log (`AC-30`), and identified deficiencies |
| `docs/evidence/rr-001/requirements.md` | Traceability mapping `RR-001` requirements to files, tests, and `AC-01`–`AC-33` |
| `docs/evidence/rr-001/test-matrix.md` | Complete 45-scenario matrix (`UT-001`–`UT-014`, `IT-001`–`IT-031`) plus separate actual test counts |
| `docs/evidence/rr-001/validation-report.md` | Exact validation commands, exit codes, test counts, and observed outputs |
| `docs/evidence/rr-001/validation.json` | Machine-readable validation summary, checks, scenario/test counts, `AC-01`–`AC-33`, and limitations |
| `docs/evidence/rr-001/security-report.md` | Security scan outcomes, `image_processing` `2.3.1` + `ruby-vips` + Ruby `3.4.13` remediations, and remaining risks |
| `docs/evidence/rr-001/known-limitations.md` | Explicit `RR-001` scope boundaries, error determinism, and panic verification methodology |
| `docs/evidence/rr-001/evidence-manifest.md` | This inventory, revision lineage, and CI reference manifest |
