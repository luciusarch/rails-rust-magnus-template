# Acceptance crosswalk

Status at evidence freeze for `a164e8e764ee72acd94089e5d0e526e1fe93511b`. Remote checks belong to the delivery report.

| Criterion | Requirement | Status | Proof |
|---|---|---|---|
| RR3-AC-01 | Preserve RR-002 | PASS | baseline.md; prior evidence tree IDs |
| RR3-AC-02 | Pinned toolchains and dependencies | PASS | environment.json |
| RR3-AC-03 | CPython verified | PASS | environment.json; local 3.12.3 remains a WSL requirement |
| RR3-AC-04 | Freeze methodology before measurement | PASS | source SHA in benchmark-results.json |
| RR3-AC-05 | Deterministic fixtures | PASS | DT-001–003 |
| RR3-AC-06 | Canonical identity | PASS | DT-004/005; dataset-manifest.json |
| RR3-AC-07 | Independent oracle | PASS | DT-006/009; correctness-report.md |
| RR3-AC-08 | Semantic equivalence | PASS | IM-008/009; correctness-report.md |
| RR3-AC-09 | Pure Ruby | PASS | IM-001 |
| RR3-AC-10 | Pure Python | PASS | IM-002 |
| RR3-AC-11 | Sequential Rust | PASS | IM-003 |
| RR3-AC-12 | Production Rayon Standard kernel rows | BLOCKED | Local WSL Standard unavailable; Smoke confirms kernel path |
| RR3-AC-13 | Hashed ordinary FFI | PASS | IM-005/010; benchmark-results.json |
| RR3-AC-14 | Distinct timing scopes | PASS | QA-007 |
| RR3-AC-15 | Exclude warm-ups | PASS | MS-002 |
| RR3-AC-16 | Monotonic clocks and optimizer safeguards | PASS | MS-001; source code |
| RR3-AC-17 | Independent processes | PASS | MS-003; PID lineage |
| RR3-AC-18 | Descriptive statistics | PASS | MS-004–007/010 |
| RR3-AC-19 | Correct throughput | PASS | MS-008; CP-006 |
| RR3-AC-20 | Speedup and efficiency | PASS | MS-009; scoped charts |
| RR3-AC-21 | Actual Rayon scaling in Standard | BLOCKED | CP-001/002 portable checks passed; local WSL rows missing |
| RR3-AC-22 | Ruby concurrency | PASS | CP-003/005/006 |
| RR3-AC-23 | Matched GVL experiment | PASS | CP-004; concurrency-report.md, Smoke scope |
| RR3-AC-24 | Peak RSS | PASS | CP-007/009; memory-cpu-report.md |
| RR3-AC-25 | CPU and GC | PASS | CP-008/010 |
| RR3-AC-26 | Supported dedicated profiles | BLOCKED | Local WSL profiling unavailable |
| RR3-AC-27 | Schema semantics | PASS | RP-006/007 |
| RR3-AC-28 | CSV consistency | PASS | RP-008 |
| RR3-AC-29 | Eight regenerated chart subjects and report | PASS | RP-009/010; evidence-manifest.md |
| RR3-AC-30 | Complete Smoke | PASS | RP-001 |
| RR3-AC-31 | Complete Standard on WSL | BLOCKED | RP-002; no local campaign evidence |
| RR3-AC-32 | Timeout/invalid input/wrong result handling | PASS | DT-010; RP-003–005 |
| RR3-AC-33 | Production and control isolation | PASS | IM-010, distinct hashes; correctness-report.md |
| RR3-AC-34 | Map and rerun 104 historical scenarios | PASS | test-matrix.md |
| RR3-AC-35 | Populate and verify 60 new scenarios | BLOCKED | WSL RP-002 and final CI QA-010 still pending at evidence freeze |
| RR3-AC-36 | Security and quality | PASS | security-report.md |
| RR3-AC-37 | Documentation and ADRs | PASS | README, five updated guides, new methodology/results/profiling/tuning and ADRs 0008–0010 |
| RR3-AC-38 | Revision-specific raw evidence | PASS | QA-006; evidence-manifest.md |
| RR3-AC-39 | Final draft PR HEAD CI | BLOCKED | Verified after evidence commit; see delivery report |
| RR3-AC-40 | Preserve main and history and push feature only | BLOCKED | History verified; feature push verified after evidence commit |
