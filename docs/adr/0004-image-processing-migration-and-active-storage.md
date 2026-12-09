# ADR-0004: `image_processing` 2.x Migration and Active Storage Backend Compatibility

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:**
  - The baseline `Gemfile` pinned `image_processing ~> 1.2` (`1.14.0` in `Gemfile.lock`), which carried two critical security advisories: `GHSA-jm85-wxjw-3vv5` (code execution via operation dispatch, fixed in `>= 2.0.3`) and `GHSA-v99p-m5vm-fqqc` (command execution via MiniMagick option names, fixed in `>= 2.0.1`).
  - Rails `8.1.4.1` Active Storage configures `config.active_storage.variant_processor = :vips` (`ActiveStorage::Transformers::Vips`), and `Dockerfile` installs `libvips` in both runtime (`base`) and build (`build`) stages.
  - Upgrading `image_processing` from `1.14.0` to `2.3.1` removed its transitive runtime dependencies on `ruby-vips` and `mini_magick`. Under `image_processing 2.3.1`, `require "image_processing/vips"` raises `LoadError` unless `ruby-vips` and native `libvips` are explicitly present.

## Decision

1. **Pin Minimum Secure `image_processing` Constraint:** Specify `gem "image_processing", "~> 2.3.0"` in `Gemfile` and preserve the resolved `image_processing (2.3.1)` in `Gemfile.lock`.
2. **Explicitly Declare the Intended Backend (`ruby-vips`):** Add `gem "ruby-vips", "~> 2.0"` (`2.3.0` with `ffi 1.17.4` in `Gemfile.lock`) to `Gemfile` rather than adding `mini_magick` or changing `variant_processor`. Only the active `:vips` backend is declared.
3. **Ensure Native `libvips` Availability Across Environments:**
   - **Ubuntu 24.04 WSL:** Install `libvips42t64` (`8.15.1-1.1build4`, providing `libvips.so.42`).
   - **GitHub Actions CI (`.github/workflows/ci.yml`):** Install `libvips42t64` in the `Install system dependencies` step.
   - **Container Image (`Dockerfile`):** Retain `libvips` in both `base` and `build` stages alongside `ARG RUBY_VERSION=3.4.13`.
4. **Verify Real Active Storage Compatibility:** Add `spec/active_storage_spec.rb` (`IT-029`–`IT-031`) verifying Rails Active Storage `:vips` initialization, real synthetic PNG variant transformation via `ActiveStorage::Variation#transform` with output dimension verification (`16x16` → `8x8`), and `image_processing`/`ruby-vips`/`config/bundler-audit.yml` constraints without mocks.

## Consequences

- `bundler-audit check --update` passes with zero vulnerabilities and empty `ignore: []` in `config/bundler-audit.yml`.
- Active Storage image variant processing remains functional with zero `LoadError` or missing `libvips.so.42` errors across Ubuntu WSL, GitHub Actions, and Docker builds.
- `mini_magick` and ImageMagick are intentionally omitted unless a downstream application explicitly configures `:mini_magick`.
