# RR-002 Evidence Package Manifest

- **Task:** RR-002 — GVL Release, Concurrency & Thread Safety
- **Baseline `main` SHA:** `50efd8c0fced13eadd1c0b9f44504c3e51949ea7`
- **Validated Code/Docs SHA (`validated_source_sha`):** `1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`
- **Historical RR-001 Evidence (`docs/evidence/rr-001/`):** Preserved byte-for-byte unchanged (`git diff origin/main -- docs/evidence/rr-001` empty).

| # | Evidence Artifact | Purpose |
|---|---|---|
| 1 | `docs/evidence/rr-002/baseline.md` | Verified starting repository, Ruby/Rust/Rails toolchains, PostgreSQL, and `libvips` baseline |
| 2 | `docs/evidence/rr-002/requirements.md` | Complete `RR2-AC-01` through `RR2-AC-36` acceptance matrix (`RR2-AC-29` pending CI push) |
| 3 | `docs/evidence/rr-002/source-audit.md` | Exact-version Ruby `3.4.13`, Magnus `0.8.5`, and `rb-sys 0.9.130` source/signature audit |
| 4 | `docs/evidence/rr-002/unsafe-safety-audit.md` | Complete `unsafe` inventory, `#![deny(unsafe_op_in_unsafe_fn)]`, and `rb_protect` cleanup proof |
| 5 | `docs/evidence/rr-002/test-matrix.md` | `45` RR-001 + `56` RR-002 (`101` combined) scenarios vs separate executed test counts |
| 6 | `docs/evidence/rr-002/concurrency-report.md` | Positive in-interval GVL progress trace, GVL-held negative control, generation & binary isolation |
| 7 | `docs/evidence/rr-002/panic-interrupt-report.md` | 7-row arbitration matrix, ordinary/adversarial panic containment, MRI interrupt lifecycle |
| 8 | `docs/evidence/rr-002/stress-report.md` | Bounded stress parameters (`2/4/8/16` callers, `RAYON_NUM_THREADS`, GC/soak seed) and outcomes |
| 9 | `docs/evidence/rr-002/validation-report.md` | Exact WSL validation commands, exit codes, and outputs for `1cb3c8ac` |
| 10 | `docs/evidence/rr-002/validation.json` | Machine-readable Schema v1 validation record |
| 11 | `docs/evidence/rr-002/security-report.md` | `bundler-audit` (1443 advisories), Brakeman, RuboCop, Clippy, lockfile & tracked-file checks |
| 12 | `docs/evidence/rr-002/known-limitations.md` | Explicit constraints (`ubf=None`, O(N) GVL snapshot, adversarial Drop leak policy, Ractors) |
| 13 | `docs/evidence/rr-002/evidence-manifest.md` | This inventory |

## Linked Engineering Documentation & ADRs (Committed in `1cb3c8ac`)

- `README.md`
- `docs/architecture.md`
- `docs/ffi-safety.md`
- `docs/concurrency.md`
- `docs/gvl-release.md`
- `docs/testing.md`
- `docs/development-setup.md`
- `docs/adr/0005-gvl-release-boundary.md`
- `docs/adr/0006-native-callback-panic-and-interrupt-policy.md`
- `docs/adr/0007-rayon-concurrency-policy.md`
