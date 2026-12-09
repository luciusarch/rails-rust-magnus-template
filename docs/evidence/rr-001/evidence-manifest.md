# RR-001 Evidence Manifest

## Revision & Artifact Lineage

| Item | Reference |
|---|---|
| Repository | `https://github.com/luciusarch/rails-rust-magnus-template` |
| Baseline Commit (`main`) | `3e4e55a70bf59b3c29eeb4037634021c6685223c` |
| Feature Branch | `feat/rr-001-foundation-hardening` |
| GitHub Issue | `https://github.com/luciusarch/rails-rust-magnus-template/issues/3` |
| Draft Pull Request | `https://github.com/luciusarch/rails-rust-magnus-template/pull/4` |
| Validated Source Commit SHA | `5be11b16192c17efac745c145f5f5b638979ade4` |
| CI Run on Validated Source SHA | `https://github.com/luciusarch/rails-rust-magnus-template/actions/runs/48342776748` (`pass`, `2m9s`) |

> **Note on Commit Ordering (Non-Circularity):** All code, tests, CI gates, and engineering documentation were finalized and validated locally and in GitHub Actions CI at `validated_source_sha` (`5be11b16192c17efac745c145f5f5b638979ade4`). The `docs/evidence/rr-001/*` files are committed in a subsequent evidence-only commit so `validation.json` and `validation-report.md` reference the exact validated source SHA without impossible self-referential commit hashes. GitHub Actions CI is then re-verified on the final pushed PR `HEAD` commit.

## Evidence Inventory

| File | Purpose |
|---|---|
| `docs/evidence/rr-001/baseline.md` | Verified baseline state, initial public API, initial toolchain, and identified deficiencies |
| `docs/evidence/rr-001/requirements.md` | Traceability mapping `RR-001` requirements to files, tests, and `AC-01`–`AC-25` |
| `docs/evidence/rr-001/test-matrix.md` | Complete `UT-001`–`UT-014` and `IT-001`–`IT-025` results and locations |
| `docs/evidence/rr-001/validation-report.md` | Exact validation commands, exit codes, test counts, and observed outputs |
| `docs/evidence/rr-001/validation.json` | Machine-readable validation summary, checks, `AC-01`–`AC-25`, and limitations |
| `docs/evidence/rr-001/security-report.md` | Security scan outcomes, `image_processing` and Ruby `3.4.13` remediations, and remaining risks |
| `docs/evidence/rr-001/known-limitations.md` | Explicit `RR-001` scope boundaries and runtime limitations |
| `docs/evidence/rr-001/evidence-manifest.md` | This inventory, revision lineage, and CI reference manifest |
