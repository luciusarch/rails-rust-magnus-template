# RR-001 Baseline Report

## Repository & Git Baseline

| Field | Observed Baseline Value |
|---|---|
| Repository URL | `https://github.com/luciusarch/rails-rust-magnus-template.git` |
| Baseline Commit SHA | `3e4e55a70bf59b3c29eeb4037634021c6685223c` |
| Baseline Commit Message | `feat: initialize rails-rust-magnus template with CI and RSpec` |
| Initial Branch | `main` (`origin/main` synchronized at `3e4e55a70bf59b3c29eeb4037634021c6685223c`) |
| Initial Working Tree Status | Clean (`nothing to commit, working tree clean`, 106 tracked files) |
| Initial GitHub Issues | None (`0` issues) |
| Initial GitHub Pull Requests | PR `#1` (`dependabot/github_actions/actions/checkout-7`, OPEN), PR `#2` (`dependabot/bundler/image_processing-2.3.0`, OPEN); both preserved untouched |
| Baseline CI Run | `https://github.com/luciusarch/rails-rust-magnus-template/actions/runs/48279889604` (`completed / success`, `2m9s`) |

## Initial Public API

- `RustCore.health_check(name)` — e.g. `RustCore.health_check("Abdullah")` → `"RustCore aktif! Merhaba, Abdullah."`
- `RustCore.parallel_sum_of_squares(numbers)` — e.g. `RustCore.parallel_sum_of_squares([1, 2, 3, 4])` → `30`
- Loaded at Rails boot via `config/initializers/rust_core.rb` requiring `lib/rust_core/rust_core`.

## Initial Toolchain & Lockfiles

- WSL OS: Ubuntu 24.04 LTS (`x86_64-linux`)
- Initial Ruby (via `mise`): `3.4.9` (`.ruby-version` and `mise.toml` pinned only `3.4`)
- Bundler: `4.0.6`
- Rust / Cargo: `1.100.1` (no `rust-toolchain.toml`; CI used `dtolnay/rust-toolchain@stable`)
- PostgreSQL: `16` (`/var/run/postgresql:5432 - accepting connections`)
- Locked dependencies: `rails 8.1.4.1`, `magnus 0.8.5`, `rb-sys 0.9.130`, `rayon 1.12.0`, `rspec-rails 8.1.0`

## Identified Technical Deficiencies

1. **Unchecked Arithmetic:** `numbers.par_iter().map(|&n| n * n).sum()` panicked in debug builds and silently wrapped (two's complement) in release builds.
2. **Implicit Ruby Type Coercion (`Float#to_int`):** Magnus `Vec<i64>` `TryConvert` called `rb_to_int`, silently truncating `Float` elements (`2.5` → `2`) instead of raising `TypeError` and allowing `#to_int` / `#to_ary` callbacks.
3. **Unseparated Crate Structure:** `ext/rust_core/src/lib.rs` mixed Magnus registration, FFI conversion, Rayon math, and unit tests in one 31-line file.
4. **Unpinned Toolchains:** `.ruby-version` and `mise.toml` lacked patch pinning, `Gemfile` had no `ruby` constraint, and `rust-toolchain.toml` did not exist.
5. **Security & Lint Failures:** `bundler-audit` reported 2 Critical CVEs in `image_processing 1.14.0` (`GHSA-jm85-wxjw-3vv5`, `GHSA-v99p-m5vm-fqqc`), `config/bundler-audit.yml` held placeholder `CVE-THAT-DOES-NOT-APPLY`, `rubocop` flagged 2 offenses in `spec/rust_core_spec.rb:9`, and pinning exact Ruby `3.4.9` triggered Brakeman `8.1.1` `Ruby2Shell` RCE warning (`CVE-2026-132825`, fixed in `3.4.13`).
6. **Minimal Tests & CI Gates:** Only 1 Rust unit test and 2 RSpec examples existed; `.github/workflows/ci.yml` lacked least-privilege `permissions`, `timeout-minutes`, `--locked`, `--all-targets`, release Rust tests, clean native rebuild, `zeitwerk:check`, `bundler-audit`, `brakeman`, `rubocop`, lockfile drift, and whitespace gates.
7. **Missing Documentation & Evidence:** Stock Rails `README.md` only; no `docs/`, ADRs, or `docs/evidence/rr-001/`.
