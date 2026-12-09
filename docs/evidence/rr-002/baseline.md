# RR-002 Baseline Verification Record

- **Task:** RR-002 — GVL Release, Concurrency & Thread Safety
- **Repository:** `https://github.com/luciusarch/rails-rust-magnus-template`
- **Active Branch:** `feat/rr-002-gvl-concurrency`
- **Tracking Issue:** `#5` (`https://github.com/luciusarch/rails-rust-magnus-template/issues/5`)
- **Starting `main` SHA (`baseline_sha`):** `50efd8c0fced13eadd1c0b9f44504c3e51949ea7`
- **Validated Code/Docs Revision (`validated_source_sha`):** `1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`
- **Prior Completed Task:** RR-001 (PR `#4` MERGED, Issue `#3` CLOSED, main CI run `48352624821`)
- **Preserved GitHub Objects:** `main` at `50efd8c0fced13eadd1c0b9f44504c3e51949ea7`, Dependabot PR `#1` (`OPEN`), Dependabot PR `#2` (`CLOSED`, unmerged), Issue `#3` (`CLOSED`), PR `#4` (`MERGED`)

## Verified Toolchain and Runtime Environment (Ubuntu 24.04 WSL)

| Component | Verified Value / Output | Exit Code |
|---|---|---|
| Ruby | `ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]` | `0` |
| Bundler | `4.0.6` (`bundle check` satisfied) | `0` |
| Rails | `8.1.4.1` | `0` |
| Rust compiler (`rustc`) | `rustc 1.100.1 (20ddd0171 2026-11-25)` | `0` |
| Cargo | `cargo 1.100.1 (3acc79c0c 2026-11-05)` | `0` |
| Magnus crate | `0.8.5` (with `rb-sys` feature enabled) | `0` |
| `rb-sys` crate | `0.9.130` (direct dependency added in `ext/rust_core/Cargo.toml`; `Cargo.lock` crate resolution unchanged) | `0` |
| Rayon crate | `1.12.0` | `0` |
| PostgreSQL | `/var/run/postgresql:5432 - accepting connections` | `0` |
| Image processing stack | `image_processing 2.3.1`, `ruby-vips 2.3.0`, `libvips42t64:amd64 8.15.1-1.1build4` | `0` |
| Baseline RR-001 historical checks | Preserved unmodified under `docs/evidence/rr-001/` | `0` |
