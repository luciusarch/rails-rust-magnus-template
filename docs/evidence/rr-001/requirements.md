# RR-001 Requirements Traceability Matrix

| Req ID | Description | Implementation Files | Test / Verification IDs | Acceptance Criteria |
|---|---|---|---|---|
| `RR-001.00` | Baseline inspection, preservation of public API and `main` | `config/initializers/rust_core.rb`, `ext/rust_core/src/lib.rs` | `IT-001`, `IT-002`, `IT-003`, `IT-025` | `AC-01`, `AC-02`, `AC-24`, `AC-25` |
| `RR-001.01` | Toolchain standardization (`Ruby 3.4.13` via `CVE-2026-132825` fix, `Bundler 4.0.6`, `Rust 1.100.1`), conservative lockfile stability | `.ruby-version`, `mise.toml`, `Gemfile`, `Gemfile.lock`, `rust-toolchain.toml`, `ext/rust_core/Cargo.toml`, `ext/rust_core/Cargo.lock`, `config/bundler-audit.yml` | `bundle check`, Cargo `--locked`, `bundler-audit`, `brakeman`, `git diff --exit-code Gemfile.lock ext/rust_core/Cargo.lock` | `AC-03`, `AC-04`, `AC-17` |
| `RR-001.02` | Separate pure Rust computation, typed errors, FFI boundary, and Magnus init | `ext/rust_core/src/{lib,compute,error,ffi}.rs` | `UT-001`–`UT-014`, `IT-001`–`IT-025`, `cargo clippy` | `AC-05`, `AC-10`, `AC-13` |
| `RR-001.03` | Checked integer arithmetic (`checked_mul`, `checked_add`, `try_fold`, `try_reduce`) | `ext/rust_core/src/compute.rs`, `ext/rust_core/src/error.rs` | `UT-001`–`UT-013`, `IT-003`–`IT-006`, `IT-018`–`IT-020`, `IT-024` | `AC-06`, `AC-07`, `AC-11`, `AC-12` |
| `RR-001.04` | Strict Ruby FFI validation (`TypeError` / `RangeError`, no Float coercion, frozen/unmutated input, recovery) | `ext/rust_core/src/ffi.rs` | `IT-007`–`IT-024` | `AC-08`, `AC-16` |
| `RR-001.05` | Magnus `0.8.5` panic boundary verification, `panic = "unwind"`, zero `unsafe`, thread-safety | `ext/rust_core/src/ffi.rs`, `ext/rust_core/src/compute.rs`, `docs/ffi-safety.md` | `UT-012`, `UT-013`, `UT-014` | `AC-09`, `AC-10` |
| `RR-001.06` | Harden GitHub Actions CI with 20 quality, test, security, and drift gates | `.github/workflows/ci.yml` | GitHub Actions run `48342776748` + final PR HEAD run | `AC-11`–`AC-17`, `AC-22`, `AC-23` |
| `RR-001.07` | Professional documentation, ADRs, security audit, and evidence package | `README.md`, `docs/*.md`, `docs/adr/*.md`, `docs/evidence/rr-001/*` | `rubocop`, `git diff --check`, `git ls-files` audit | `AC-18`–`AC-21`, `AC-25` |
