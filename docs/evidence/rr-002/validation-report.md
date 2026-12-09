# RR-002 Corrective Local & CI Validation Report

- **Corrective branch:** `fix/rr-002-concurrency-test-reliability`
- **Corrective base (`main`):** `9330697f649b49d49f96b8f0c825c5e3d6a146b1`
- **Validated source revision:** `566c8f7e82082b7907b17ea5a2efbb86074eb896` (`validated_source_sha` in `validation.json`)
- **Historical RR-001 baseline:** `50efd8c0fced13eadd1c0b9f44504c3e51949ea7`; its evidence remains unchanged.

## 1. Local Validation

The full validation matrix ran on Ubuntu 24.04 WSL using Ruby `3.4.13`, Bundler `4.0.6`, Rust/Cargo `1.100.1`, Rails `8.1.4.1`, Magnus `0.8.5`, and `rb-sys 0.9.130`.

| Check | Command | Exit | Actual result |
|---|---|---:|---|
| Rust formatting | `cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check` | 0 | Formatted cleanly |
| Clippy, default | `cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings` | 0 | No warnings |
| Clippy, hooks | `cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr002-test-hooks -- -D warnings` | 0 | No warnings |
| Rust debug, default | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked` | 0 | 35 passed, 0 failed, 0 ignored |
| Rust debug, hooks | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked --features rr002-test-hooks` | 0 | 35 passed, 0 failed, 0 ignored |
| Rust release, default | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release` | 0 | 35 passed, 0 failed, 0 ignored |
| Rust release, hooks | `cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr002-test-hooks` | 0 | 35 passed, 0 failed, 0 ignored |
| Production extension | `mise exec ruby@3.4.13 -- bundle exec rake clobber compile` and direct binary load/`TestHooks` exclusion assertion | 0 | `lib/rust_core/rust_core.so`, 613,776 bytes; `PROD_NO_TEST_HOOKS_OK` |
| Isolated test-hooks extension | `mise exec ruby@3.4.13 -- bundle exec ruby script/build_rr002_test_hooks.rb` | 0 | `tmp/rr002_test_hooks/rust_core.so`, 679,952 bytes |
| Rails database | `RAILS_ENV=test mise exec ruby@3.4.13 -- bundle exec rails db:prepare` | 0 | Prepared |
| Zeitwerk | `mise exec ruby@3.4.13 -- bundle exec rails zeitwerk:check` | 0 | `All is good!` |
| Full RSpec suite | `RAILS_ENV=test mise exec ruby@3.4.13 -- bundle exec rspec --format documentation` | 0 | 58 examples, 0 failures |
| Bundler Audit | `mise exec ruby@3.4.13 -- bundle exec bundler-audit check --update` | 0 | 1,443 advisories; no vulnerabilities found |
| Brakeman | `mise exec ruby@3.4.13 -- bundle exec brakeman --no-pager --exit-on-warn --exit-on-error` | 0 | 80 checks; 0 errors, 0 warnings |
| RuboCop | `mise exec ruby@3.4.13 -- bundle exec rubocop` | 0 | 34 files inspected; no offenses |
| Lockfile/hygiene | Lockfile diff, `git diff --check`, tracked binary/sensitive-file check, and RR-001 evidence comparison | 0 | No lockfile drift; no whitespace errors or tracked generated/sensitive files; RR-001 evidence unchanged |

The first production-isolation assertion attempted `require "rust_core"` although the extension is loaded from `lib/rust_core/rust_core.so`; that assertion failed to load the extension. The corrected direct-path load and `TestHooks` absence assertion passed. This was a validation-command path correction, not an extension build failure.

## 2. Repeatability & Scenario Results

- RR2-REG-007: 128 fresh generations; 128 accepted acknowledgements; 128 post-completion acknowledgements rejected; 128 exact drops; 0 observed failures.
- RR2-REG-008: 24 positive and 24 negative controls; 48 exact drops; 0 observed failures. Protocol traces establish ordering without Ruby scheduling markers.
- RR2-REG-009: 24 pending-interrupt cycles; per cycle method entry/state initialization/protected call `1/1/1`, trampoline entry `0`, exact drop `1`, original exception preserved, recovery sum `30`; 0 observed failures.
- Mandatory scenario accounting: 45/45 RR-001 plus 59/59 RR-002 = 104/104 passed, with 0 failed and 0 blocked.
- RR-002 acceptance criteria: 39 total; AC-01..AC-39 are tracked in `requirements.md`. AC-29 remains pending until final corrective PR HEAD CI is verified.

## 3. Corrective Pull Request CI

- **Draft PR:** [#7](https://github.com/luciusarch/rails-rust-magnus-template/pull/7), title `RR-002: Harden concurrency test reliability and interrupt verification`.
- **Verified source/evidence HEAD:** `ed0f45c1a00bc2679b97ecb4dc02895269991d4d`.
- **GitHub Actions:** [Run 48383581994](https://github.com/luciusarch/rails-rust-magnus-template/actions/runs/48383581994) — `success`; all 26 mandatory workflow steps completed successfully.
- **`RR2-AC-29`:** `PASS`.

The CI run above validates all corrective code/tests and the first evidence commit. A final PR-head run is required after this CI evidence update is pushed. No merge is authorized.
