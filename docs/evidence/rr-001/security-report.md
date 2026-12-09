# RR-001 Security Report

## 1. Security Tools Executed (on `5be11b16192c17efac745c145f5f5b638979ade4`)

| Tool | Scope | Final Result |
|---|---|---|
| `bundle exec bundler-audit check --update` | All gems in `Gemfile.lock` against `ruby-advisory-db` (`1443` advisories) | **PASS** — `0` vulnerabilities found |
| `bundle exec brakeman --no-pager --exit-on-warn --exit-on-error` | Rails static security analysis (`80` checks) | **PASS** — `0` errors, `0` warnings |
| `cargo clippy --locked --all-targets -- -D warnings` | Rust FFI, compute, error, and test code | **PASS** — `0` warnings |
| `bundle exec rubocop` | Ruby & Rails omakase static checks (`28` files) | **PASS** — `0` offenses |
| `git ls-files` & `.gitignore` audit | Tracked secrets, `.env*`, `*.key`, `target/`, `tmp/`, native `.so`/`.dll`/`.bundle` | **PASS** — `0` secrets or compiled artifacts tracked |

## 2. Resolved Security Findings

1. **Critical Gem Advisories on `image_processing 1.14.0` (Resolved):**
   - Baseline `bundler-audit` reported `GHSA-jm85-wxjw-3vv5` (Code execution through operation dispatch, fixed in `>= 2.0.3`) and `GHSA-v99p-m5vm-fqqc` (Command execution through MiniMagick option names, fixed in `>= 2.0.1`).
   - **Remediation:** Conservatively updated `image_processing` to `~> 2.0` (`2.3.1` in `Gemfile.lock`) without upgrading unrelated gems, and removed the placeholder `CVE-THAT-DOES-NOT-APPLY` from `config/bundler-audit.yml`.
2. **Critical Ruby RCE Advisory `CVE-2026-132825` on Ruby `3.4.9` (Resolved):**
   - After pinning exact `.ruby-version` to `3.4.9`, Brakeman `8.1.1` reported a High-confidence Remote Code Execution warning (`Ruby2Shell`: `CVE-2026-132825`, affecting Ruby `3.4.0`–`3.4.12` and fixed in `>= 3.4.13`).
   - **Remediation:** Upgraded the pinned Ruby 3.4 patch version from `3.4.9` to `3.4.13` across `.ruby-version`, `mise.toml`, and `Gemfile.lock` (staying on Ruby 3.4 without migrating to Ruby 4) and documented the change in `ADR-0001`.
3. **FFI Type Truncation (`Float#to_int`) & Implicit Coercion (Resolved):**
   - Magnus `0.8.5` generic `Vec<i64>` `TryConvert` invoked `rb_to_int`, silently truncating `Float` elements (`2.5` → `2`) and running `#to_int` / `#to_ary`. Replaced with strict `RArray::from_value`, `Integer::from_value`, and `RString::from_value` in `ext/rust_core/src/ffi.rs`.
4. **Release-Mode Arithmetic Wraparound (Resolved):**
   - Replaced unchecked `n * n` and `.sum()` with `checked_mul` and `checked_add` via Rayon `try_fold` + `try_reduce` in `ext/rust_core/src/compute.rs`.

## 3. Unresolved / Out-of-Scope Risks & Limitations

- **GVL Contention:** Ruby's GVL is held during `RustCore.parallel_sum_of_squares` (explicit GVL release is scoped to `RR-002`).
- **Unbounded Array Allocation:** Very large Ruby `Array` inputs allocate a proportional `Vec<i64>` before parallel reduction; input-size/memory-budget policies can be tuned per downstream project or in `RR-002`/`RR-003`.
- **Magnus `fatal` Panic Behavior:** Unexpected internal Rust panics caught by Magnus raise Ruby `fatal` (`rb_exc_fatal`), which terminates unrescued Ruby execution rather than raising `StandardError`; mitigated by panic-free code paths and zero `unsafe` blocks.
