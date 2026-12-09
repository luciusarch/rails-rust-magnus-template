# Rails–Rust Magnus Template (`rails-rust-magnus-template`)

A production-oriented, deterministic, and security-hardened Ruby on Rails + Rust native extension foundation powered by [Magnus](https://github.com/matsadler/magnus), [`rb-sys`](https://github.com/oxidize-rb/rb-sys), and [Rayon](https://github.com/rayon-rs/rayon).

---

## 1. Project Overview

`rails-rust-magnus-template` provides a verified baseline for integrating safe, compiled Rust native extensions into a Ruby on Rails 8.1 application backed by PostgreSQL 16. Rather than mixing FFI marshalling, unchecked integer arithmetic, and application logic in a single file, the native extension (`ext/rust_core`) enforces strict Ruby-to-Rust boundary validation, checked integer arithmetic, pure Rust computation layers, and automated CI quality and security gates.

## 2. Purpose of the Shared Foundation

This repository serves as the shared engineering foundation for 14 independent Ruby + Rust software systems across architecture analysis, acoustic intelligence, environmental analytics, knowledge graphs, data quality, imaging, observability, documentation compilation, financial verification, and performance engineering.

To preserve a clean separation between shared infrastructure and domain products, this repository contains **no domain-specific application features**. Every downstream project inherits:

- Pinned, reproducible Ruby and Rust toolchains.
- Clean separation between Ruby FFI bindings and pure Rust computation.
- Explicit input validation (`TypeError`) and overflow/range enforcement (`RangeError`).
- Comprehensive Rust unit tests (debug and release) and real native RSpec integration coverage.
- Enforceable CI/CD security, lint, formatting, and lockfile-drift gates.

## 3. Architecture Overview

The native extension follows a strict unidirectional boundary model:

```text
Ruby/Rails Application
        |
        v
Magnus FFI Boundary
        |
        v
Owned Rust Data
        |
        v
Pure Rust Computation
        |
        v
Rayon Parallel Workers
        |
        v
Checked Result / Typed Error
        |
        v
Ruby Return Value / Exception
```

Ruby `Value` handles never cross into Rayon worker threads. All Ruby inputs are validated and copied into owned Rust types (`Vec<i64>`, `String`) on the calling Ruby thread before Rayon parallel execution begins. See [docs/architecture.md](docs/architecture.md) and [docs/ffi-safety.md](docs/ffi-safety.md) for full details.

## 4. Technology Stack

| Component | Verified Version | Purpose |
|---|---|---|
| Ruby | `3.4.13` | Host runtime (`.ruby-version`, `mise.toml`, `Gemfile`; upgraded from baseline `3.4.9` for `CVE-2026-132825`) |
| Bundler | `4.0.6` | Ruby dependency resolution and lockfile management |
| Rails | `8.1.4.1` | Web application framework & Zeitwerk autoloading |
| Rust / Cargo | `1.100.1` | Native extension compiler and toolchain (`rust-toolchain.toml`) |
| Magnus | `0.8.5` | Safe Rust bindings to the Ruby C API |
| `rb-sys` (crate / gem) | `0.9.130` / `0.9.130` | Ruby C API bindings and `rake-compiler` integration |
| Rayon | `1.12.0` | Data-parallel worker pool over owned Rust slices |
| PostgreSQL | `16` | Primary relational database |
| RSpec Rails | `8.1.0` | Ruby and native extension integration test suite |
| Active Storage Image Stack | `image_processing 2.3.1` (`~> 2.3.0`), `ruby-vips 2.3.0` (`~> 2.0`), `libvips42t64` | Rails Active Storage `:vips` variant processing (`GHSA-jm85-wxjw-3vv5` & `GHSA-v99p-m5vm-fqqc` remediated) |
| Security & Lint Tools | `bundler-audit 0.9.3`, `brakeman 8.1.1`, `rubocop 1.93.0` (`rubocop-rails-omakase 1.1.0`), `clippy`, `rustfmt` | Automated vulnerability, static security, and style gates |

## 5. Repository Structure

```text
rails-rust-magnus-template/
├── .github/
│   ├── dependabot.yml
│   └── workflows/ci.yml              # 20-gate CI workflow
├── config/
│   ├── bundler-audit.yml             # Advisory audit configuration
│   ├── database.yml                  # PostgreSQL configuration
│   └── initializers/rust_core.rb     # Loads compiled RustCore extension at Rails boot
├── docs/
│   ├── architecture.md               # Layered design and thread-safety boundaries
│   ├── development-setup.md          # Ubuntu WSL setup guide
│   ├── ffi-safety.md                 # Input validation, overflow, and panic boundary policy
│   ├── testing.md                    # Rust & Ruby test methodology
│   ├── adr/                          # Architecture Decision Records (0001–0004)
│   └── evidence/rr-001/              # Verification audit trail & test traceability
├── ext/rust_core/
│   ├── Cargo.lock                    # Locked Rust dependency graph
│   ├── Cargo.toml                    # Rust crate manifest
│   ├── extconf.rb                    # rb_sys/mkmf Makefile generator
│   └── src/
│       ├── lib.rs                    # Magnus #[magnus::init] & Ruby module registration
│       ├── ffi.rs                    # Strict Ruby Value validation & exception mapping
│       ├── compute.rs                # Pure Rust checked parallel computation & UT-001..014
│       └── error.rs                  # Typed ComputeError variants & deterministic public message
├── spec/
│   ├── active_storage_spec.rb        # Active Storage :vips & dependency smoke tests (IT-029..031)
│   └── rust_core_spec.rb             # Real native extension integration tests (IT-001..028)
├── .ruby-version                     # Pinned Ruby 3.4.13
├── Dockerfile                        # Production container build (Ruby 3.4.13 + libvips)
├── Gemfile / Gemfile.lock            # Pinned Ruby dependencies
├── mise.toml                         # mise tool pin (Ruby 3.4.13)
├── Rakefile                          # rake-compiler ExtensionTask for rust_core
└── rust-toolchain.toml               # Pinned Rust 1.100.1 (rustfmt, clippy)
```

## 6. Prerequisites

- **Operating System:** Ubuntu 24.04 LTS (native Linux or Windows Subsystem for Linux 2 — Ubuntu WSL).
- **System Packages:** `build-essential`, `libclang-dev` (required by `bindgen` inside `rb-sys-build`), `libpq-dev`, `libvips42t64` (required by `ruby-vips` / Active Storage `:vips`), `postgresql-client`, `git`, and `curl`.
- **Database:** PostgreSQL 16 running and accepting local connections on port `5432`.

## 7. Ubuntu WSL Setup

On Windows hosts, all Ruby, Rails, Bundler, Rust, Cargo, PostgreSQL, and Git commands must execute inside Ubuntu WSL (not Windows PowerShell directly). When invoking WSL from a Windows shell, ensure a clean Linux `PATH` so Windows binaries do not shadow WSL toolchains:

```bash
cd /home/luciusarch/dev/rails-rust-magnus-template
pwd
pg_isready
```

For full step-by-step WSL setup instructions, see [docs/development-setup.md](docs/development-setup.md).

## 8. Ruby Installation

Ruby `3.4.13` is pinned in `.ruby-version`, `mise.toml`, and `Gemfile` (upgraded from initial `3.4.9` to remediate `CVE-2026-132825`). Using [`mise`](https://mise.jdx.dev/):

```bash
mise install
ruby --version   # ruby 3.4.13 ...
bundle --version # 4.0.6
```

## 9. Rust Installation

Rust `1.100.1` (`minimal` profile with `rustfmt` and `clippy`) is pinned in `rust-toolchain.toml`. With [`rustup`](https://rustup.rs/):

```bash
rustup show
rustc --version  # rustc 1.100.1 ...
cargo --version  # cargo 1.100.1 ...
```

## 10. PostgreSQL Configuration

Ensure PostgreSQL 16 is running locally (`pg_isready` exits `0`), then prepare the Rails test database:

```bash
RAILS_ENV=test bundle exec rails db:prepare
```

## 11. Dependency Installation

Install locked Ruby dependencies without modifying `Gemfile.lock`:

```bash
bundle check || bundle install
```

Rust crate dependencies are locked in `ext/rust_core/Cargo.lock` and verified with `--locked` flags during Cargo commands.

## 12. Native Extension Compilation

Compile the Rust native extension into `lib/rust_core/rust_core.so`:

```bash
bundle exec rake compile
```

To guarantee a clean build from source without stale `.so` artifacts:

```bash
bundle exec rake clobber compile
```

## 13. Ruby Usage Examples

`config/initializers/rust_core.rb` automatically loads `RustCore` during Rails boot:

```ruby
RustCore.health_check("Abdullah")
# => "RustCore aktif! Merhaba, Abdullah."

RustCore.parallel_sum_of_squares([1, 2, 3, 4])
# => 30

RustCore.parallel_sum_of_squares([])
# => 0

RustCore.parallel_sum_of_squares([-3, 4])
# => 25
```

## 14. Error Handling Contract

`RustCore.parallel_sum_of_squares` enforces strict Ruby type and 64-bit integer range contracts with **zero implicit coercion** (`#to_ary` and `#to_int`, including `Float#to_int`, are never invoked):

| Condition | Example Input | Raised Ruby Exception |
|---|---|---|
| Top-level input is not an `Array` | `nil`, `"123"`, `123` | `TypeError` |
| Array element is not an `Integer` | `[1, "2"]`, `[1, 2.5]`, `[nil]`, `[true]`, `[false]`, `[:symbol]`, `[[1, 2]]` | `TypeError` |
| Element outside signed 64-bit range (`i64::MIN..=i64::MAX`) | `[2**63]`, `[-(2**63) - 1]` | `RangeError` |
| Squaring an element overflows `i64` | `[3_037_000_500]` | `RangeError` (`"sum of squares exceeds the signed 64-bit integer range"`) |
| Summing squared terms overflows `i64` | `[2_147_483_648, 2_147_483_648]` | `RangeError` (`"sum of squares exceeds the signed 64-bit integer range"`) |

`RustCore.health_check` accepts a Ruby `String` and raises `TypeError` for non-String inputs. Failed calls leave caller inputs unmutated and never corrupt subsequent calls.

## 15. Test Commands

Run the full validation suite in Ubuntu WSL:

```bash
# Rust formatting, lints, debug tests, and release tests
cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings
cargo test --manifest-path ext/rust_core/Cargo.toml --locked
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release

# Clean native rebuild and Rails/RSpec integration tests
bundle exec rake clobber compile
RAILS_ENV=test bundle exec rails db:prepare
RAILS_ENV=test bundle exec rails zeitwerk:check
RAILS_ENV=test bundle exec rspec

# Security, style, and repository hygiene
bundle exec bundler-audit check --update
bundle exec brakeman --no-pager
bundle exec rubocop
git diff --check
```

See [docs/testing.md](docs/testing.md) for the complete 45-scenario test matrix (`14` Rust + `31` Ruby integration scenarios, plus regression tests).

## 16. CI Pipeline

GitHub Actions (`.github/workflows/ci.yml`) enforces 20 mandatory quality gates on pushes and pull requests to `main`, including least-privilege `contents: read` permissions, PostgreSQL 16 health verification, pinned Ruby `3.4.13` and Rust `1.100.1` setup, `cargo fmt`, `cargo clippy -D warnings`, debug and release `cargo test --locked`, clean `rake clobber compile`, `rails db:prepare`, `rails zeitwerk:check`, `rspec`, `bundler-audit`, `brakeman`, `rubocop`, lockfile drift prevention, and `git diff --check`.

## 17. Security Considerations

- **Memory & FFI Safety:** `ext/rust_core/src/` contains zero `unsafe` blocks. Ruby objects are validated and extracted into owned Rust memory before Rayon worker threads run.
- **Arithmetic Integrity:** Checked multiplication (`checked_mul`) and checked addition (`checked_add`) behave identically across debug and release builds, eliminating silent wraparound.
- **Panic Boundary:** Magnus `0.8.5` wraps registered callbacks in `std::panic::catch_unwind` and translates unexpected panics into Ruby `fatal` exceptions (`rb_exc_fatal`). Crate profiles keep `panic = "unwind"`.
- **Repository Hygiene:** `.gitignore` excludes `.env*`, `config/*.key`, `ext/*/target/`, `tmp/`, and compiled native artifacts (`lib/*/*.so`, `*.dll`, `*.bundle`). Never commit credentials or binaries.

## 18. Troubleshooting

- **Stale native binary (`rust_core.so`):** If RSpec tests behave as if Rust edits did not apply, run `bundle exec rake clobber compile` to purge `tmp/` and rebuild `lib/rust_core/rust_core.so`.
- **`bindgen` / `libclang` build errors:** Ensure `libclang-dev` is installed in Ubuntu (`sudo apt-get install -y libclang-dev`).
- **`pg_isready` fails:** Start PostgreSQL inside Ubuntu WSL (`sudo service postgresql start`) and ensure port `5432` is listening.
- **WSL `PATH` interference:** Always run commands inside Ubuntu WSL with Linux tool shims ahead of system paths rather than mixing Windows executables.

## 19. Contribution Workflow

1. Create a GitHub issue describing the scoped task.
2. Branch from synchronized `main` using a descriptive feature branch (`feat/<task-id>-...`).
3. Keep commits logical and verifiable; never force-push or push directly to `main`.
4. Run all Rust, Rails, security, style, and lockfile checks locally before opening a Draft PR.
5. Verify all GitHub Actions CI gates pass on the final PR `HEAD` commit.

## 20. Roadmap and Current Limitations

### Foundation Roadmap

- `RR-000`: Initial Setup — Completed.
- `RR-001`: Foundation Hardening & FFI Safety — Current milestone.
- `RR-002`: GVL and Concurrency Management — Planned.
- `RR-003`: Benchmark and Profiling Infrastructure — Planned.
- `RR-004`: Docker, Documentation and Template Release — Planned.

### Current Limitations (RR-001)

- **No explicit GVL release:** Ruby's Global VM Lock is held for the duration of `RustCore.parallel_sum_of_squares` (`rb_thread_call_without_gvl` is out of scope until `RR-002`).
- **No benchmark suite or performance claims:** Throughput/latency comparisons between Ruby and Rust are intentionally omitted until `RR-003` builds reproducible benchmarks.
- **No production container/deployment hardening:** Docker/Kamal production orchestration belongs to `RR-004`.
