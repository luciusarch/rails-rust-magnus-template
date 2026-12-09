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
