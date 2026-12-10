# Development Setup Guide (Ubuntu 24.04 WSL)

## 1. Environment Policy

All Ruby, Rails, Bundler, Rust, Cargo, PostgreSQL, and Git commands for this repository must run inside **Ubuntu WSL**, never natively in Windows PowerShell.

When launching WSL commands from Windows PowerShell, set a clean Linux-only `PATH` so Windows tools (which can contain spaces/parentheses or shadow Linux shims) are not injected before WSL toolchains:

```powershell
wsl.exe -d Ubuntu -- bash -lc 'export PATH=/home/luciusarch/.local/share/mise/shims:/home/luciusarch/.local/bin:/home/luciusarch/.cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin && cd /home/luciusarch/dev/rails-rust-magnus-template && ruby -v && cargo --version'
```

## 2. System Packages

Inside Ubuntu WSL:

```bash
sudo apt-get update
sudo apt-get install -y build-essential libclang-dev libpq-dev libvips42t64 postgresql postgresql-client git curl
```

- `libclang-dev` is required by `bindgen` inside `rb-sys-build` when compiling `magnus` / `rb-sys`.
- `libvips42t64` provides `libvips.so.42`, required by Rails Active Storage `:vips` variant processing via `ruby-vips` and `image_processing ~> 2.3.0`.

## 3. Pinned Ruby & Rust Toolchains

- **Ruby `3.4.13`** (pinned in `.ruby-version`, `mise.toml`, and `Gemfile`):
  ```bash
  mise install
  ruby --version
  bundle --version
  ```
- **Rust `1.100.1`** (pinned in `rust-toolchain.toml` with `rustfmt` and `clippy`, `minimal` profile):
  ```bash
  rustup show
  rustc --version
  cargo --version
  ```

## 4. PostgreSQL 16 Verification

```bash
pg_isready
# Expected: /var/run/postgresql:5432 - accepting connections
```

If PostgreSQL is stopped:

```bash
sudo service postgresql start
```

## 5. Dependency Install & Native Build

```bash
bundle check || bundle install
bundle exec rake clobber compile
bundle exec ruby script/build_rr002_test_hooks.rb
RAILS_ENV=test bundle exec rails db:prepare
RAILS_ENV=test bundle exec rspec
```

`bundle exec rake clobber compile` builds the ordinary production extension (`lib/rust_core/rust_core.so`, without `RustCore::TestHooks`), while `script/build_rr002_test_hooks.rb` builds the isolated `rr002-test-hooks` binary into gitignored `tmp/rr002_test_hooks/rust_core.so` required by the GVL probe and panic/interrupt subprocess specs.

## RR-003 local WSL acceptance

Run from an isolated, clean checkout on genuine Ubuntu WSL. Before switching
revisions, inspect `git status --short --branch` and `git worktree list --porcelain`.
Keep other builds and campaigns idle. Fetch the feature branch only and read
the implementation SHA from its separate evidence commit:

```bash
git fetch origin feat/rr-003-benchmark-profiling
source_sha=$(git show FETCH_HEAD:docs/evidence/rr-003/validation.json |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["source_sha"])')
git switch --detach "$source_sha"
git status --porcelain
mise exec ruby@3.4.13 -- bash
```

Inside that shell, verify Ruby 3.4.13, Bundler 4.0.6, Rust/Cargo 1.100.1,
CPython 3.12.3 and PostgreSQL availability. Use the documented local database
role. Store command logs outside this checkout before running Rake clobber,
which clears ignored build outputs under `tmp`.

```bash
set -euo pipefail
export BUNDLE_FROZEN=true
ruby --version
bundle --version
bundle check
rustc --version
cargo --version
python3 -VV
pg_isready
cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr002-test-hooks -- -D warnings
cargo test --manifest-path ext/rust_core/Cargo.toml --locked
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --features rr002-test-hooks
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr002-test-hooks
bundle exec rake clobber compile
test -f lib/rust_core/rust_core.so
bundle exec ruby -Ilib -rrust_core/rust_core -e 'raise "hooks leaked" if RustCore.const_defined?(:TestHooks) || RustCore.const_defined?(:BenchmarkHooks)'
bundle exec ruby script/build_rr002_test_hooks.rb
test -f tmp/rr002_test_hooks/rust_core.so
RAILS_ENV=test bundle exec rails db:prepare
RAILS_ENV=test bundle exec rails zeitwerk:check
RAILS_ENV=test bundle exec rspec --format documentation
bundle exec bundler-audit check --update
bundle exec brakeman --no-pager --exit-on-warn --exit-on-error
bundle exec rubocop
git diff --exit-code Gemfile.lock ext/rust_core/Cargo.lock
git diff --check
git diff --check origin/main...HEAD
if git ls-files | grep -E '\.env|\.key|\.so|\.dll|\.bundle|target/|tmp/|lib/rust_core|\.i64$|\.cprofile$'; then exit 1; fi

cargo build --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr003-bench --bin rr003_bench
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr003-bench -- -D warnings
python3 benchmarks/runner.py capabilities
script/run_benchmarks build-control --output-dir tmp/rr003/control
python3 -m unittest discover -s benchmarks/tests -v
script/run_benchmarks run --profile smoke --output-dir tmp/rr003/smoke
script/run_benchmarks validate --input tmp/rr003/smoke/benchmark-results.json
RR003_TEST_RESULTS=tmp/rr003/smoke/benchmark-results.json python3 -m unittest discover -s benchmarks/tests -v

script/run_benchmarks run --profile standard --output-dir tmp/rr003/standard
script/run_benchmarks validate --input tmp/rr003/standard/benchmark-results.json
script/run_benchmarks report --input tmp/rr003/standard/benchmark-results.json --output-dir tmp/rr003/report
script/run_profiling --size 100000 --seed 424242 --output-dir tmp/rr003/profiling
```

Check that Standard says `complete` and has 78 profile configurations, 394
planned and successful campaign processes (25 cold discards), and 5,220
measured samples. Record the actual exit status of each command. If a command
fails, preserve its output and the partial result before investigating. The
runner writes a partial JSON even when the campaign exhausts its budget. Run
`validate` on any partial that retains the schema and disclose its shortfall.

For evidence handoff, retain raw Standard JSON, dataset manifest, CSV,
Markdown, eight SVGs, profiling results, compact profiling summaries and the
command log. Generate an SHA-256 manifest from inside `tmp/rr003`:

```bash
(
  cd tmp/rr003
  sha256sum standard/benchmark-results.json standard/dataset-manifest.json \
    standard/benchmark-summary.csv report/benchmark-summary.csv \
    report/benchmark-report.md report/*.svg profiling/profiling-results.json \
    profiling/python-*.json profiling/capture-hashes.json > wsl-handoff.sha256
  sha256sum -c wsl-handoff.sha256
)
git status --porcelain
```

Attach the verified evidence to the existing draft linked to issue #8.
Include source SHA, host class, actual counts, validation commands and
profiling limitations. Review filenames and contents for personal paths,
secrets and credentials. Keep generated fixtures, binaries and raw cProfile
out of Git; retain cProfile in controlled storage and include its hash and an
authorized durable reference. Commit reviewed evidence separately from the
measurement source so the recorded code and layout stay reproducible.
