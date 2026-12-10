# Testing Strategy & Commands (`RR-002`)

## 1. Multi-Layer Test Architecture

1. **Pure Rust & Bridge Unit Tests (`ext/rust_core/src/compute.rs`, `error.rs`, `gvl.rs`):**
   - Verify pure checked arithmetic (`UT-001`–`UT-014`), `CallbackState` lifecycle, 7-row arbitration, panic payload disposal (`RR2-UT-001`–`RR2-UT-016`, `RR2-REG-001`–`002` unit coverage) in both **debug** and **release** profiles with `--locked`.
2. **Production Native RSpec Integration & Stress Tests (`spec/rust_core_spec.rb`, `spec/active_storage_spec.rb`, `spec/concurrency_stress_spec.rb`):**
   - Exercise ordinary production `lib/rust_core/rust_core.so` (`IT-001`–`IT-031`, `RR2-IT-001`–`012`, `RR2-IT-015`, `RR2-IT-024`, `RR2-REG-003`, `RR2-ST-001`–`008`, `RR2-ST-010`) including separate `RAYON_NUM_THREADS` subprocesses and OS-level `Process.waitpid2` watchdogs (`spec/support/subprocess_watchdog.rb`).
3. **Isolated Test-Hooks Subprocess Tests (`spec/concurrency_hooks_spec.rb`, `spec/panic_interrupt_spec.rb`):**
   - Build `tmp/rr002_test_hooks/rust_core.so` via `bundle exec ruby script/build_rr002_test_hooks.rb` (`--features rr002-test-hooks`), never modifying `lib/rust_core/rust_core.so`.
   - Exercise deterministic GVL-free progress and protocol event ordering (`RR2-IT-013`, `RR2-REG-004`–`008`), GVL-held negative control (`RR2-IT-014`), armed production barrier snapshot/GC isolation (`RR2-IT-016`–`019`), pre-method/pre-callback/in-flight Ruby interrupts (`RR2-IT-020`–`022`, `RR2-REG-009`, `RR2-ST-009`), live subprocess panic containment (`RR2-IT-023`), simultaneous panic+interrupt arbitration (`RR2-REG-001`), and adversarial destructor panic (`RR2-REG-002`).

Scenario counts (`45` RR-001 + `59` RR-002 = `104` combined named scenarios) are tracked separately from executed Rust test functions, RSpec examples, and subprocess executions.

## 2. Rust Unit Test Coverage (`UT-001`–`UT-014` + Helper/Determinism Tests)

- `UT-001`–`UT-005`: Valid small positive, empty, zero, negative, and mixed slices.
- `UT-006`–`UT-009`: Exact boundary around $\lfloor \sqrt{2^{63}-1} \rfloor = 3\,037\,000\,499$, `3_037_000_500`, `i64::MAX`, and `i64::MIN`.
- `UT-010`: Accumulation overflow (`[2_147_483_648, 2_147_483_648]`).
- `UT-011`: Sum of squares `1..=1000` (`333_833_500`).
- `UT-012`: Deterministic fixed-seed 4,096-element dataset compared against a serial checked reference implementation.
- `UT-013`: Repeated identical parallel execution (32 iterations) verifying deterministic output.
- `UT-014`: Compile-time `cfg!(panic = "unwind")` verification plus an isolated `#[cfg(test)]`-only Rayon panic propagation and `catch_unwind` recovery test confirming the process stays healthy and subsequent `parallel_sum_of_squares` calls succeed.
- **Additional Unit/Regression Tests:** `format_health_check`, `ComputeError` formatting and `public_message()` tests, and multi-thread (`1, 2, 4, 8` threads) deterministic overflow message regression tests (`19` Rust tests total, separate from the `14` named `UT` scenarios).

## 3. Ruby Integration Test Coverage (`IT-001`–`IT-031` + Deterministic Regression)

- `IT-001`–`IT-006`: Native module loading, `health_check("Abdullah")`, empty/positive/negative/mixed arrays.
- `IT-007`–`IT-015`: Strict `TypeError` rejection for non-Arrays (`"123"`, `nil`, `123`) and non-Integer elements (`String`, `Float`, `nil`, `true`, `false`, nested `Array`, `Symbol`).
- `IT-016`–`IT-020`: `RangeError` for out-of-range Bignums (`2**63`, `-(2**63) - 1`), exact boundary `[3_037_000_499]`, deterministic multiplication overflow, and deterministic accumulation overflow (`"sum of squares exceeds the signed 64-bit integer range"`).
- `IT-021`–`IT-025`: Frozen arrays, caller array non-mutation, valid calls immediately after errors, repeated deterministic calls, and full Rails boot + `config/initializers/rust_core.rb` verification.
- `IT-026`–`IT-028`: Custom Ruby object coercion rejection (`#to_ary`, `#to_int`, and combined `#to_ary` + `#to_int`) verifying zero forbidden coercion invocations and healthy subsequent valid calls.
- `IT-029`–`IT-031`: Active Storage `:vips` initialization, real synthetic `16x16` PNG variant processing (`8x8` output) via `ActiveStorage::Variation#transform`, and `image_processing ~> 2.3.0` (`2.3.1`) / `ruby-vips ~> 2.0` / `config/bundler-audit.yml` checks (`32` RSpec examples total, separate from the `31` named `IT` scenarios).

## 4. Standard Validation Commands (Ubuntu WSL)

```bash
# Rust formatting, Clippy, debug tests, and release tests (both feature sets)
cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr002-test-hooks -- -D warnings
cargo test --manifest-path ext/rust_core/Cargo.toml --locked
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --features rr002-test-hooks
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr002-test-hooks

# Clean production native build, test-hook exclusion check, and isolated test-hooks build
bundle exec rake clobber compile
bundle exec ruby -Ilib -rrust_core/rust_core -e 'raise "TestHooks leaked" if RustCore.const_defined?(:TestHooks)'
bundle exec ruby script/build_rr002_test_hooks.rb

# Rails & RSpec validation (all 58 examples including subprocess/stress suites)
RAILS_ENV=test bundle exec rails db:prepare
RAILS_ENV=test bundle exec rails zeitwerk:check
RAILS_ENV=test bundle exec rspec --format documentation

# Security & lint gates
bundle exec bundler-audit check --update
bundle exec brakeman --no-pager --exit-on-warn --exit-on-error
bundle exec rubocop
git diff --check
```

## RR-003 portable benchmark checks

The dedicated CI job builds isolated artifacts, runs Python standard-library
tests and verifies the Smoke evidence and report round-trip. Existing
foundation gates continue to cover the production and RR-002 test-hook
extensions, Rails and security checks. See [benchmark commands](../benchmarks/README.md)
and the [local regression and Standard commands](development-setup.md#rr-003-local-wsl-acceptance).
