# Testing Strategy & Commands (`RR-001`)

## 1. Two-Layer Test Architecture

1. **Pure Rust Unit Tests (`ext/rust_core/src/compute.rs`, `error.rs`):**
   - Test `parallel_sum_of_squares`, `format_health_check`, and `ComputeError` directly in both **debug** and **release** profiles (`UT-001`–`UT-014`).
   - Run with `--locked` to enforce `Cargo.lock` fidelity.
2. **Real Native RSpec Integration Tests (`spec/rust_core_spec.rb`):**
   - Exercise the real compiled `lib/rust_core/rust_core.so` extension inside the booted Rails test environment (`IT-001`–`IT-025`).
   - Never mock away native FFI calls for acceptance-critical scenarios.

## 2. Rust Unit Test Coverage (`UT-001`–`UT-014`)

- `UT-001`–`UT-005`: Valid small positive, empty, zero, negative, and mixed slices.
- `UT-006`–`UT-009`: Exact boundary around $\lfloor \sqrt{2^{63}-1} \rfloor = 3\,037\,000\,499$, `3_037_000_500`, `i64::MAX`, and `i64::MIN`.
- `UT-010`: Accumulation overflow (`[2_147_483_648, 2_147_483_648]`).
- `UT-011`: Sum of squares `1..=1000` (`333_833_500`).
- `UT-012`: Deterministic fixed-seed 4,096-element dataset compared against a serial checked reference implementation.
- `UT-013`: Repeated identical parallel execution (32 iterations) verifying deterministic output.
- `UT-014`: Compile-time `cfg!(panic = "unwind")` verification plus an isolated `#[cfg(test)]`-only Rayon panic propagation and `catch_unwind` recovery test confirming the process stays healthy and subsequent `parallel_sum_of_squares` calls succeed.

## 3. Ruby Integration Test Coverage (`IT-001`–`IT-025`)

- `IT-001`–`IT-006`: Native module loading, `health_check("Abdullah")`, empty/positive/negative/mixed arrays.
- `IT-007`–`IT-015`: Strict `TypeError` rejection for non-Arrays (`"123"`, `nil`, `123`) and non-Integer elements (`String`, `Float`, `nil`, `true`, `false`, nested `Array`, `Symbol`).
- `IT-016`–`IT-020`: `RangeError` for out-of-range Bignums (`2**63`, `-(2**63) - 1`), exact boundary `[3_037_000_499]`, multiplication overflow, and accumulation overflow.
- `IT-021`–`IT-025`: Frozen arrays, caller array non-mutation, valid calls immediately after errors, repeated deterministic calls, and full Rails boot + `config/initializers/rust_core.rb` verification.

## 4. Standard Validation Commands (Ubuntu WSL)

```bash
# Rust formatting, Clippy, debug tests, and release tests
cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings
cargo test --manifest-path ext/rust_core/Cargo.toml --locked
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release

# Always clobber and recompile to avoid testing stale .so binaries
bundle exec rake clobber compile

# Rails & RSpec validation
RAILS_ENV=test bundle exec rails db:prepare
RAILS_ENV=test bundle exec rails zeitwerk:check
RAILS_ENV=test bundle exec rspec --format documentation

# Security & lint gates
bundle exec bundler-audit check --update
bundle exec brakeman --no-pager
bundle exec rubocop
git diff --check
```
