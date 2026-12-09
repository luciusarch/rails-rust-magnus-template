# RR-002 Security & Dependency Audit Report

- **Validated Corrective Source Revision:** Recorded in `validation.json` after the corrective source commit.

## 1. Ruby Dependency Vulnerability Audit (`bundler-audit`)

- **Command:** `bundle exec bundler-audit check --update`
- **Exit Code:** `0`
- **Advisory DB Commit:** `42b7067c1038dd81ccac1ce45283fa3fb1ad6165` (`1443 advisories`, updated `2026-12-09 17:30:23 +0100`)
- **Result:** `No vulnerabilities found` (`config/bundler-audit.yml` has zero exclusions)
- **Notable Preserved Security Baselines:** Ruby `3.4.13`, `image_processing 2.3.1`, `ruby-vips 2.3.0`, `libvips42t64 8.15.1-1.1build4`

## 2. Static Security & Lint Gates

| Gate | Exact Command | Exit Code | Result |
|---|---|---|---|
| Brakeman | `bundle exec brakeman --no-pager --exit-on-warn --exit-on-error` | `0` | `Brakeman v8.1.1`: `Errors: 0`, `Security Warnings: 0` across `80` checks |
| RuboCop | `bundle exec rubocop` | `0` | `34 files inspected, no offenses detected` |
| Rust Clippy (`default`) | `cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings` | `0` | Zero warnings (`#![deny(unsafe_op_in_unsafe_fn)]` enforced) |
| Rust Clippy (`rr002-test-hooks`) | `cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr002-test-hooks -- -D warnings` | `0` | Zero warnings |

## 3. Cargo & Lockfile Integrity

- **Change Scope:** Enabled Magnus `0.8.5` `rb-sys` feature and declared direct dependency `rb-sys = { version = "0.9.130", default-features = false }` in `ext/rust_core/Cargo.toml`. Added `[features] default = []; rr002-test-hooks = []`.
- **`Cargo.lock` Diff:** Added only `"rb-sys",` under `rust_core`'s `dependencies` list; zero new crate versions or transitive upgrades introduced.
- **Drift Check:** `git diff --exit-code Gemfile.lock ext/rust_core/Cargo.lock` exited `0`.
- **Tracked Sensitive / Binary File Check:** `git ls-files` audit confirmed zero `.env`, `.key`, `.so`, `.dll`, `.bundle`, `target/`, `tmp/`, or `lib/rust_core/` artifacts tracked.
