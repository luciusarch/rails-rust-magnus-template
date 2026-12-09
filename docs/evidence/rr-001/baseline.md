# RR-001 Baseline Report

## Repository & Git Baseline

| Field | Observed Baseline Value |
|---|---|
| Repository URL | `https://github.com/luciusarch/rails-rust-magnus-template.git` |
| Baseline Commit SHA | `3e4e55a70bf59b3c29eeb4037634021c6685223c` |
| Baseline Commit Message | `feat: initialize rails-rust-magnus template with CI and RSpec` |
| Initial Branch | `main` (`origin/main` synchronized at `3e4e55a70bf59b3c29eeb4037634021c6685223c`) |
| Initial Working Tree Status | Clean (`nothing to commit, working tree clean`, 106 tracked files) |
| Initial GitHub Issues | None (`0` issues at baseline; Issue `#3` created for RR-001) |
| Initial GitHub Pull Requests | PR `#1` (`dependabot/github_actions/actions/checkout-7`, OPEN), PR `#2` (`dependabot/bundler/image_processing-2.3.0`, OPEN); both preserved untouched |
| Baseline CI Run | `https://github.com/luciusarch/rails-rust-magnus-template/actions/runs/48279889604` (`completed / success`, `2m9s`) |

## Initial Public API

- `RustCore.health_check(name)` — e.g. `RustCore.health_check("Abdullah")` → `"RustCore aktif! Merhaba, Abdullah."`
- `RustCore.parallel_sum_of_squares(numbers)` — e.g. `RustCore.parallel_sum_of_squares([1, 2, 3, 4])` → `30`
- Loaded at Rails boot via `config/initializers/rust_core.rb` requiring `lib/rust_core/rust_core`.

## Initial Toolchain & Lockfiles

- WSL OS: Ubuntu 24.04 LTS (`x86_64-linux`)
- Initial Ruby (via `mise`): `3.4.9` (`.ruby-version` and `mise.toml` pinned only `3.4`; `Dockerfile` referenced `ARG RUBY_VERSION=4.0.2`)
- Bundler: `4.0.6`
- Rust / Cargo: `1.100.1` (no `rust-toolchain.toml`; CI used `dtolnay/rust-toolchain@stable`)
- PostgreSQL: `16` (`/var/run/postgresql:5432 - accepting connections`)
- Locked dependencies at baseline: `rails 8.1.4.1`, `magnus 0.8.5`, `rb-sys 0.9.130`, `rayon 1.12.0`, `rspec-rails 8.1.0`, `image_processing 1.14.0` (with transitive `ruby-vips 2.3.0` + `mini_magick 5.4.1`)

## Baseline & Early-Phase Failure / Interruption Log (`AC-30`)

During Phase A inspection and the initial takeover recovery, the following non-zero exits, missing prerequisites, and interrupted checks were observed and subsequently resolved:

| Check / Event | Command / Context | Exit Code / State | Failure / Interruption Reason | Resolution & Re-Verification |
|---|---|---|---|---|
| Baseline `bundler-audit` | `bundle exec bundler-audit check --update` on `3e4e55a` (`image_processing 1.14.0`) | Non-zero (`FAIL`) | Reported 2 Critical CVEs (`GHSA-jm85-wxjw-3vv5`, `GHSA-v99p-m5vm-fqqc`) and `config/bundler-audit.yml` held dummy `CVE-THAT-DOES-NOT-APPLY` | Resolved by `image_processing ~> 2.3.0` (`2.3.1`), removing dummy ignore (`ignore: []`), and re-running `bundler-audit check --update` (`exit 0`, `1443` advisories, `0` vulnerabilities) |
| Baseline `rubocop` | `bundle exec rubocop` on `3e4e55a` (`spec/rust_core_spec.rb:9`) | Non-zero (`FAIL`) | Two `Layout/SpaceInsideArrayLiteralBrackets` offenses on `[1, 2, 3, 4]` | Fixed spacing (`[ 1, 2, 3, 4 ]`) without disabling cop; re-run `bundle exec rubocop` (`exit 0`, `29` files, `0` offenses) |
| Ruby `3.4.9` Brakeman scan | `bundle exec brakeman` after pinning `.ruby-version` to `3.4.9` | Non-zero (`FAIL`) | High-confidence `Ruby2Shell` RCE warning (`CVE-2026-132825` / `GHSA-8452-w857-wpmw` / `GHSA-34m4-m9fh-gqp5`) | Upgraded pinned Ruby 3.4 patch to `3.4.13` across `.ruby-version`, `mise.toml`, `Gemfile.lock`, and `Dockerfile`; re-run `brakeman` (`exit 0`, `0` warnings) |
| Interrupted Phase A baseline command(s) | Prior Phase A session quality-check task terminated before completion / unrecoverable prior workspace artifacts | `null` (`INTERRUPTED / INCOMPLETE` in Phase A) | Prior Phase A session ran concurrently and left incomplete baseline logs outside this conversation | Treated strictly as incomplete until full re-execution in Ubuntu WSL on `37598cb80da37c8a0076243edc92f5ea138d3ed4` (all checks re-executed cleanly with exit code `0`) |
| Post-`2.3.1` Active Storage backend & `libvips42t64` | Initial `image_processing ~> 2.0` (`2.3.1`) upgrade on `602718d` | `LoadError` / Missing `libvips.so.42` | `image_processing 2.3.1` dropped transitive `ruby-vips`, and Ubuntu WSL lacked `libvips42t64` | Explicitly added `gem "ruby-vips", "~> 2.0"`, installed `libvips42t64` (`8.15.1-1.1build4`) in WSL and CI, and verified `IT-029`–`IT-031` (`exit 0`) |

## Identified Technical Deficiencies (All Remediated in RR-001)

1. **Unchecked Arithmetic:** `numbers.par_iter().map(|&n| n * n).sum()` panicked in debug builds and silently wrapped (two's complement) in release builds.
2. **Implicit Ruby Type Coercion (`Float#to_int`):** Magnus `Vec<i64>` `TryConvert` called `rb_to_int`, silently truncating `Float` elements (`2.5` → `2`) instead of raising `TypeError` and allowing `#to_int` / `#to_ary` callbacks.
3. **Unseparated Crate Structure:** `ext/rust_core/src/lib.rs` mixed Magnus registration, FFI conversion, Rayon math, and unit tests in one 31-line file.
4. **Unpinned Toolchains & Dockerfile Drift:** `.ruby-version` and `mise.toml` lacked patch pinning, `Gemfile` had no `ruby` constraint, `Dockerfile` pinned `4.0.2`, and `rust-toolchain.toml` did not exist.
5. **Security, Backend & Lint Deficiencies:** `image_processing 1.14.0` carried Critical CVEs (`GHSA-jm85-wxjw-3vv5`, `GHSA-v99p-m5vm-fqqc`), `2.3.1` dropped transitive `ruby-vips`, Ruby `3.4.9` triggered `CVE-2026-132825`, `config/bundler-audit.yml` held placeholder `CVE-THAT-DOES-NOT-APPLY`, and `rubocop` failed on `spec/rust_core_spec.rb:9`.
6. **Minimal Tests & CI Gates:** Only 1 Rust unit test and 2 RSpec examples existed; `.github/workflows/ci.yml` lacked least-privilege `permissions`, `timeout-minutes`, `libvips42t64`, `--locked`, `--all-targets`, release Rust tests, clean native rebuild, `zeitwerk:check`, `bundler-audit`, `brakeman`, `rubocop`, lockfile drift, and whitespace gates.
7. **Missing Documentation & Evidence:** Stock Rails `README.md` only; no `docs/`, ADRs, or `docs/evidence/rr-001/`.
