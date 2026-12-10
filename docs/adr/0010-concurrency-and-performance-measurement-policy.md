# ADR 0010 — Concurrency and performance measurement policy

Retain the production Magnus/GVL path. Compare held and released variants in
an isolated, default-off build with shared validation, snapshot and kernel.
Measure calls individually, aggregate concurrent throughput from actual
group wall time, and verify Rayon worker counts in fresh subprocesses.

**Consequence.** Results characterize the full release bridge for a measured
workload. The ordinary library has no benchmark hooks and profiling remains
outside the primary campaign.
