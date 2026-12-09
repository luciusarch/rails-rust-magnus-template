# RR-002 Local & CI Validation Report

- **Revision Lineage Strategy:** Code, tests, CI workflow, and engineering docs reside at **`validated_source_sha = 1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`**. This evidence package validates that exact immutable tree without creating self-referential commit hashes.
- **Starting `main` (`baseline_sha`):** `50efd8c0fced13eadd1c0b9f44504c3e51949ea7`

## 1. Local Ubuntu WSL Validation Checks (All Executed on `1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`)

| Check | Exact Command (inside Ubuntu WSL repo) | Exit Code | Actual Result Summary |
|---|---|---|---|
| Ruby / Bundler / Rust | `ruby -v`, `bundle -v`, `rustc --version`, `cargo --version` | `0` | Ruby `3.4.13`, Bundler `4.0.6`, `rustc 1.100.1`, `cargo 1.100.1` |
| Bundler & PG & libvips | `bundle check`, `pg_isready`, `dpkg-query -W libvips42t64` | `0` | Satisfied; `/var/run/postgresql:5432 - accepting connections`; `libvips42t64 8.15.1-1.1build4` |
| Rust fmt | `cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check` | `0` | Formatted cleanly |
| Clippy (default) | `cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings` | `0` | Zero warnings |
| Clippy (test hooks) | `cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr002-test-hooks -- -D warnings` | `0` | Zero warnings |
| Rust tests (debug, default) | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked` | `0` | `35 passed; 0 failed; 0 ignored` |
| Rust tests (debug, hooks) | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked --features rr002-test-hooks` | `0` | `35 passed; 0 failed; 0 ignored` |
| Rust tests (release, default) | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release` | `0` | `35 passed; 0 failed; 0 ignored` |
| Rust tests (release, hooks) | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr002-test-hooks` | `0` | `35 passed; 0 failed; 0 ignored` |
| Production build & exclusion | `bundle exec rake clobber compile` + `RustCore.const_defined?(:TestHooks)` check | `0` | `lib/rust_core/rust_core.so` (`613,776` B); `PROD_NO_TEST_HOOKS_OK` |
| Instrumented isolated build | `bundle exec ruby script/build_rr002_test_hooks.rb` | `0` | `tmp/rr002_test_hooks/rust_core.so` (`645,024` B) |
| Rails DB & Zeitwerk | `RAILS_ENV=test bundle exec rails db:prepare` & `rails zeitwerk:check` | `0` | DB prepared; `All is good!` |
| Full RSpec suite | `RAILS_ENV=test bundle exec rspec --format documentation` | `0` | `55 examples, 0 failures` (`6.17 s`) |
| Bundler Audit | `bundle exec bundler-audit check --update` | `0` | `1443 advisories` (`commit 42b7067c1038...`), `No vulnerabilities found` |
| Brakeman | `bundle exec brakeman --no-pager --exit-on-warn --exit-on-error` | `0` | `Brakeman v8.1.1`, `Errors: 0`, `Security Warnings: 0` |
| RuboCop | `bundle exec rubocop` | `0` | `34 files inspected, no offenses detected` |
| Lockfiles & Hygiene | `git diff --exit-code Gemfile.lock ext/rust_core/Cargo.lock`, `git diff --check`, `git diff origin/main -- docs/evidence/rr-001`, tracked binary check | `0` | Zero drift, zero whitespace issues, `docs/evidence/rr-001/` untouched, `ZERO_SENSITIVE_OR_BINARY_FILES_TRACKED` |

## 2. GitHub Actions CI Status

- **Draft PR:** `https://github.com/luciusarch/rails-rust-magnus-template/pull/6`
- **Verified CI Run (`b01757c90b90a395aebbec2d87fb8fd5f8e5a92b`):** `https://github.com/luciusarch/rails-rust-magnus-template/actions/runs/48368566929` — **`success`** (`Foundation Quality, FFI & Security Gates`, `6m20s`, all mandatory Rust, isolation, RSpec, Bundler Audit, Brakeman, RuboCop, lockfile drift, tracked-file, and git diff checks passed).
- **`RR2-AC-29`:** `PASS` (this evidence-only update adds zero source/workflow/test edits and triggers a final PR HEAD CI verification run).
