# RR-002 Bounded Concurrency & Stress Report

- **Validated Corrective Source Revision:** Recorded in `validation.json` after the corrective source commit.
- **Production Extension Under Test:** `lib/rust_core/rust_core.so` (`613,776` bytes, verified `TestHooks` absent in stress subprocesses)
- **Watchdog:** `spec/support/subprocess_watchdog.rb` (`Process.spawn` + new process group + monotonic deadline + `TERM`/`KILL` reaping)

| Scenario | Parameters (Threads / Iters / Seed / Workload) | Timeout | Observed Outcome & Exit Status |
|---|---|---|---|
| `RR2-ST-001` | `2` Ruby threads x `10` iters (`20` ops), `(1..1000)` (`expected = 333,833,500`) | `20s` | `exit 0`, `total_ops: 20`, 0 failures |
| `RR2-ST-002` | `4` Ruby threads x `10` iters (`40` ops), `(1..1000)` | `20s` | `exit 0`, `total_ops: 40`, 0 failures |
| `RR2-ST-003` | `8` Ruby threads x `10` iters (`80` ops), `(1..1000)` | `20s` | `exit 0`, `total_ops: 80`, 0 failures |
| `RR2-ST-004` | `16` Ruby threads x `10` iters (`160` ops), `(1..1000)` | `20s` | `exit 0`, `total_ops: 160`, 0 failures |
| `RR2-ST-005` | Isolated subprocess `RAYON_NUM_THREADS=1`, `(1..2000)` | `15s` | `exit 0`, exact sum verified |
| `RR2-ST-006` | Separate subprocesses `RAYON_NUM_THREADS=2, 4, 8`, `4` Ruby callers x `5` iters (`-1000..1000`) | `15s` each | `exit 0` across all 3 pool sizes |
| `RR2-ST-007` | `8` threads x `20` iters (`160` ops) rotating valid `(1..500)`, Float `TypeError`, overflow `RangeError` | `20s` | `exit 0`, `160` total isolated ops, deterministic `"sum of squares exceeds the signed 64-bit integer range"` message |
| `RR2-ST-008` | `8` workers x `15` iters (`120` ops) + background Ruby thread running allocations, `GC.start`, `GC.compact` | `25s` | `exit 0`, `120` ops, `gc_cycles >= 1`, no crash or mismatch |
| `RR2-ST-009` | `12` sequential `Thread#raise` interrupt cycles against `probe_without_gvl` + recovery check | `20s` | `exit 0`, `caught: 12`, `drop_count: 12`, `recovery_sum: 30` |
| `RR2-ST-010` | Seed `0x5252_3030_325F_534F` (`5931856642762036047`), `4,096` elements `(-50_000..50_000)`, `8` callers x `25` iters (`200` ops) with 10% overflow injections & periodic `GC.start` | `30s` | `exit 0`, `timed_out: false`, `completed_ops: 200` |

## Live Captured `RR2-ST-010` Subprocess Output

```json
{
  "seed": 5931856642762036047,
  "dataset_size": 4096,
  "callers": 8,
  "iterations": 25,
  "completed_ops": 200
}
```

## Corrective Probe Repeatability (`RR2-REG-007`, `RR2-REG-008`)

- `RR2-REG-007`: `128` fresh-generation producer/observer interleavings, `128` accepted acknowledgements, `0` observed failures, and `128` exact cleanup drops; each native probe is capped at `100ms`, with a `25s` subprocess watchdog.
- `RR2-REG-008`: `24` positive and `24` GVL-held negative controls, `0` observed failures, and `48` exact cleanup drops; each subprocess is capped at `25s`.
- **Full RSpec result:** `58 examples, 0 failures`, exit code `0`.
- The positive synchronized trace is entry → observer Ruby work completed → acknowledgement accepted → native acknowledgement observed → completion. The negative trace is entry → native timeout → acknowledgement rejected.

## Corrective Pending-Interrupt Repeatability (`RR2-REG-009`)

- **Exact runtime:** Ruby `3.4.13`.
- **Repetitions:** `24` fresh generations, each with a `15s` process watchdog.
- **Observed per repetition:** native method entry `1`, owned state initialization `1`, protected call attempt `1`, trampoline execution `0`, exact drop count `1`, original `PendingNativeInterruptError` and message preserved.
- **Recovery:** subsequent sum `30`; **observed failures:** `0`; **full RSpec exit code:** `0`.
