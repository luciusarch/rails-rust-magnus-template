# Validation report

Executed on `a164e8e764ee72acd94089e5d0e526e1fe93511b`. Suite counts and named scenario counts are reported separately.
Evidence-freeze acceptance totals {'PASS': 33, 'BLOCKED': 7}.

Local WSL Standard/profiling and post-evidence remote checks are explicitly outside these logs.
Cloud adaptations used the managed Ruby toolchains, Docker socket readiness, an external schema file and writable advisory/cache paths.

### 01log

```sh
ruby --version
```

Exit 0. ruby 3.4.13 (2026-11-19 revision 48857d6f2e) +PRISM [x86_64-linux]

Raw log SHA-256 `73569f5e21037cfcbd27cd0a2e3406223cfbd1cbd50c66b9c33b130622dc1991`.

### 02log

```sh
bundle --version
```

Exit 0. 4.0.6

Raw log SHA-256 `c8b6d7eee0f9b7cb68c21aaed40c90476b72c8f4b843d0686591cdbb13724034`.

### 03log

```sh
bundle check
```

Exit 0. The Gemfile's dependencies are satisfied

Raw log SHA-256 `c98ac32c9fa6b9d4ab4578017b8e217afd7989cb947cd3bdf5b80e07e7cab391`.

### 04log

```sh
rustc --version
```

Exit 0. rustc 1.100.1 (20ddd0171 2026-11-25)

Raw log SHA-256 `4df38f0787bb5f9394510b32099dc8eb20b95c34ba517335aca0a1e9afd65eaf`.

### 05log

```sh
cargo --version
```

Exit 0. cargo 1.100.1 (3acc79c0c 2026-11-05)

Raw log SHA-256 `ebd7bb0145f6e359952d668b58f92ead8ac3544ae7f40bb44a417c951f6c4889`.

### 06log

```sh
python3 -VV
```

Exit 0. Python 3.12.14 (main, Aug 25 2026, 14:00:49) [Clang 22.1.3 ]

Raw log SHA-256 `1136b347106711865de4555f802cbe2530f9f9a0802157234e7d833ee0465278`.

### 07log

```sh
docker exec rails-rust-cloud-pg16 pg_isready -h /socket -U postgres
```

Exit 0. /socket:5432 - accepting connections

Raw log SHA-256 `1c3c48f8c784369b977ccfaf9214969a2d3a9ce9e73426a6dfa3986e1083662b`.

### 08log

```sh
cargo fmt --manifest-path ext/rust_core/Cargo.toml -- --check
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 09log

```sh
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets -- -D warnings
```

Exit 0.     Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.02s

Raw log SHA-256 `a13905646e2aed93ec6ea9ed6ac91490a4e01f91af0215c3965279a910612149`.

### 10log

```sh
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr002-test-hooks -- -D warnings
```

Exit 0.     Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.03s

Raw log SHA-256 `736e2582f563605dd272e5fb977840b0c0767377d27b6940c440caf75eec7157`.

### 11log

```sh
cargo test --manifest-path ext/rust_core/Cargo.toml --locked
```

Exit 0. test result: ok. 35 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s / test result: ok. 0 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s

Raw log SHA-256 `38e8f582016db463cb3a53fc73dcb0a178759fb8691959630f1dad545f55fb5d`.

### 12log

```sh
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --features rr002-test-hooks
```

Exit 0. test result: ok. 35 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s / test result: ok. 0 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s

Raw log SHA-256 `7a68bd64e74e136b4b4090a716317c12d93c2a232d17e9d372fb8cd772055e9e`.

### 13log

```sh
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release
```

Exit 0. test result: ok. 35 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s / test result: ok. 0 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s

Raw log SHA-256 `62048c44bab899e9247abcad5e9a6e150eddf97e03cda60ad2e08dbefb4407e9`.

### 14log

```sh
cargo test --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr002-test-hooks
```

Exit 0. test result: ok. 35 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s / test result: ok. 0 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s

Raw log SHA-256 `e01dd45ffd14bef1eef7bb2d2072988ba94c73d7e8ea3c727fe021643d16b197`.

### 15log

```sh
bundle exec rake clobber compile
```

Exit 0. cargo rustc  --manifest-path ../../../../ext/rust_core/Cargo.toml --target-dir target --lib --profile release -- -C linker=gcc -L native=<cloud-tools>/ruby/lib -C link-arg=-lm -l pthread

Raw log SHA-256 `b47523abc490949123299f7dccc64661ca70e3a21262150520512ef069f11753`.

### 16log

```sh
test -f lib/rust_core/rust_core.so
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 17log

```sh
bundle exec ruby -Ilib -rrust_core/rust_core -e 'raise "TestHooks leaked" if RustCore.const_defined?(:TestHooks)'
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 18log

```sh
bundle exec ruby script/build_rr002_test_hooks.rb
```

Exit 0.     Finished `release` profile [optimized] target(s) in 13.26s / Built isolated rr002-test-hooks extension at <checkout>/tmp/rr002_test_hooks/rust_core.so (680576 bytes)

Raw log SHA-256 `0d42106a8d6c024d508854b1ea3c6d59336e994844fa040e30188a8b1bdbdde5`.

### 19log

```sh
test -f tmp/rr002_test_hooks/rust_core.so
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 20log

```sh
RAILS_ENV=test bundle exec rails db:prepare
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 21log

```sh
RAILS_ENV=test bundle exec rails zeitwerk:check
```

Exit 0. All is good!

Raw log SHA-256 `b72900d20b063373acc32103fa91dc57beae4caa9edc2adc0b023fa4d6b3e541`.

### 22log

```sh
RAILS_ENV=test bundle exec rspec --format documentation
```

Exit 0. 58 examples, 0 failures

Raw log SHA-256 `3ae3e345c1ca1aa32670793a2248b2b79fa2197becf607dcb253022021254daa`.

### 23log

```sh
bundle exec bundler-audit check --update
```

Exit 0. No vulnerabilities found

Raw log SHA-256 `e756a72d054320b95b413d99e371fb18419dadeb91d72632a0e0d9578da4552f`.

### 24log

```sh
bundle exec brakeman --no-pager --exit-on-warn --exit-on-error
```

Exit 0. No warnings found

Raw log SHA-256 `1a4efa12ba0b9d507e770226fa225eedd7aef94c178678f1baf8d4d1468282bf`.

### 25log

```sh
bundle exec rubocop
```

Exit 0. 40 files inspected, no offenses detected

Raw log SHA-256 `f23ad7bf2e53fff279de847508539c02d8e51607b451863d4ae6d054ade076f7`.

### 26log

```sh
git diff --exit-code Gemfile.lock ext/rust_core/Cargo.lock
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 27log

```sh
git diff --check
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 28log

```sh
git diff --check origin/main...HEAD
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 29log

```sh
bundle exec ruby -Ilib -rrust_core/rust_core -e 'abort if RustCore.const_defined?(:BenchmarkHooks)'
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 30log

```sh
if git ls-files | grep -E '\.env|\.key|\.so|\.dll|\.bundle|target/|tmp/|lib/rust_core|\.i64$|\.cprofile$'; then exit 1; fi
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 31log

```sh
cargo build --manifest-path ext/rust_core/Cargo.toml --locked --release --features rr003-bench --bin rr003_bench
```

Exit 0.    Compiling rust_core v0.1.0 (<checkout>/ext/rust_core) /     Finished `release` profile [optimized] target(s) in 0.32s

Raw log SHA-256 `ae10f36699b8ba70a1c09812bafe8fd1e7682bd2b9abecf7f6eab0aeb5ed191a`.

### 32log

```sh
cargo clippy --manifest-path ext/rust_core/Cargo.toml --locked --all-targets --features rr003-bench -- -D warnings
```

Exit 0.     Checking rust_core v0.1.0 (<checkout>/ext/rust_core) /     Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.08s

Raw log SHA-256 `961ed3de031a1df322461f8c2f52b25711912dd1b422fb53d618834ce456232e`.

### 33log

```sh
script/run_benchmarks capabilities
```

Exit 0. "backend": "Linux wait4",

Raw log SHA-256 `4b97c8b00543046b8336f5e7508a02d8c6ed44dce7e6b97076b66eed8a0314c1`.

### 34log

```sh
script/run_benchmarks build-control --output-dir tmp/rr003/control
```

Exit 0. cargo rustc  --manifest-path ../../../../ext/rust_core/Cargo.toml --target-dir target --lib --profile release -- -C linker=gcc -L native=<cloud-tools>/ruby/lib -C link-arg=-lm -l pthread

Raw log SHA-256 `273276b54a815598ea4a99abfe0c791fc63b3af92ce58933b192a136d4f9e32b`.

### 35log

```sh
python3 -m unittest discover -s benchmarks/tests -v
```

Exit 0. Ran 14 tests in 6.229s / OK (skipped=1)

Raw log SHA-256 `d18ec0fe4fc3e48948959c11d0faeec94af9eda7f8cc176b2935a79c6856716a`.

### 36log

```sh
script/run_benchmarks run --profile smoke --output-dir tmp/rr003/smoke
```

Exit 0. complete: 35 configurations, 60 workers; <checkout>/tmp/rr003/smoke/benchmark-results.json

Raw log SHA-256 `439a68d2285f902b0576a019e62a9a2ddc9104c87d9904c68511e7054a18ea82`.

### 37log

```sh
script/run_benchmarks validate --input tmp/rr003/smoke/benchmark-results.json
```

Exit 0. validated complete smoke evidence

Raw log SHA-256 `2690fbddd4561d8b96a83adbaeba19ee378cbe02b120f3b743b92378383ef824`.

### 38log

```sh
script/run_benchmarks report --input tmp/rr003/smoke/benchmark-results.json --output-dir tmp/rr003/regenerated
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 39log

```sh
RR003_TEST_RESULTS=tmp/rr003/smoke/benchmark-results.json python3 -m unittest discover -s benchmarks/tests -v
```

Exit 0. Ran 14 tests in 6.258s / OK

Raw log SHA-256 `2ba1cd6cd2d1d92b53a8835bdf67e47d1b98bc98f6ce6956e022a5cc796daa18`.

### 40log

```sh
git status --porcelain
```

Exit 0. Completed without output

Raw log SHA-256 `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.

### 41log

```sh
PYTHONPATH=benchmarks python3 - <<'PY'
import json
import os
import subprocess
from pathlib import Path
from processes import launch
from builds import worker
from plan import configuration

root = Path("tmp/rr003")
raw = json.loads((root / "smoke/benchmark-results.json").read_text())
data = next(row for row in raw["datasets"] if row["size"] == 10000)
fixture = root / "smoke/fixtures" / (data["id"] + ".i64")
cell = configuration("rust_serial", "kernel", 10000, 1, 1)
_, argv = worker(root / "control", cell, fixture, data["reference_result"], 0, 1)
result = launch(argv, os.environ.copy(), 5)
print("wait4 rss_bytes={} user_ns={} system_ns={}".format(
    result["peak_rss_bytes"], result["user_cpu_ns"], result["system_cpu_ns"]))
assert result["exit_code"] == 0 and result["peak_rss_bytes"] > 0
gnu = Path("<cloud-tools>/rr003-tools/usr/bin/time")
subprocess.run([str(gnu), "-f", "GNU time independent rss_KiB=%M user_s=%U system_s=%S", *argv], check=True)
print("Accounting runs are independent. Python parent pre-exec RSS and GNU time precision can differ.")
PY
```

Exit 0. GNU time independent rss_KiB=1296 user_s=0.00 system_s=0.00 / wait4 rss_bytes=11735040 user_ns=2009000 system_ns=0

Raw log SHA-256 `b7b816f75fac1054a9e5ade66f9dc3ed2ea9d831aadcaa94088e691ff02abf76`.

## First pass correction

Feature Clippy exited 101 on the previous implementation revision because it required `as_chunks` instead of constant-width `chunks_exact`. The final source reran the feature Clippy and full Smoke gates.
