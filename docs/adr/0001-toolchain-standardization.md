# ADR-0001: Toolchain Standardization and Dependency Pinning

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:** The baseline repository pinned only Ruby minor version `3.4` in `.ruby-version` and `mise.toml`, omitted a `ruby` directive in `Gemfile`, had `ARG RUBY_VERSION=4.0.2` in `Dockerfile`, lacked `rust-toolchain.toml`, and used floating `dtolnay/rust-toolchain@stable` in CI. After initially pinning exact Ruby `3.4.9`, Brakeman `8.1.1` reported a High-confidence RCE warning (`Ruby2Shell`, `CVE-2026-132825`, `GHSA-8452-w857-wpmw`, `GHSA-34m4-m9fh-gqp5`, affecting Ruby `3.4.0`–`3.4.12` and fixed in `3.4.13`). Additionally, `Gemfile` pinned `image_processing ~> 1.2` (`1.14.0`), which carries two Critical CVEs (`GHSA-jm85-wxjw-3vv5` and `GHSA-v99p-m5vm-fqqc`).

## Decision

1. Pin Ruby `3.4.13` across `.ruby-version`, `mise.toml`, `Gemfile` (`ruby file: ".ruby-version"`), and `Dockerfile` (`ARG RUBY_VERSION=3.4.13`). Staying on Ruby `3.4.13` remediates `CVE-2026-132825` (`GHSA-8452-w857-wpmw` / `GHSA-34m4-m9fh-gqp5`) while honoring the constraint not to migrate to Ruby 4.
2. Pin exact Rust `1.100.1` with `components = ["rustfmt", "clippy"]` and `profile = "minimal"` in `rust-toolchain.toml` and in `.github/workflows/ci.yml`.
3. Preserve `ext/rust_core/Cargo.toml` and `Cargo.lock` (`magnus 0.8.5`, `rb-sys 0.9.130`, `rayon 1.12.0`) and require `--locked` on Cargo lint/test commands.
4. Update `image_processing` to `~> 2.3.0` (`2.3.1` in `Gemfile.lock`) with explicit `gem "ruby-vips", "~> 2.0"` without upgrading unrelated gems, and remove the dummy `CVE-THAT-DOES-NOT-APPLY` entry from `config/bundler-audit.yml` (see [ADR-0004](0004-image-processing-migration-and-active-storage.md)).

## Consequences

- Local WSL and GitHub Actions CI run identical Ruby and Rust compiler versions.
- CI detects lockfile drift via `git diff --exit-code Gemfile.lock ext/rust_core/Cargo.lock`.
- `bundler-audit check --update` passes cleanly without exclusions or `continue-on-error`.
