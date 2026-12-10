# Cloud Smoke process resources

Linux wait4 measured whole-worker peak RSS and user/system CPU. RSS includes the
runtime and fixture setup, ranges from 16,936,960 to 16,936,960 bytes and is
converted from KiB. User CPU ranges 0–72,030,000 ns and
system CPU 0–59,767,000 ns. See [raw records](benchmark-results.json)
for per-process GC and timing. The independent GNU time diagnostic is in the
[validation report](validation-report.md#41log).

The separate Rust serial sanity check recorded GNU time peak RSS of 1,296 KiB
and wait4 peak RSS of 11,735,040 bytes. These numbers do not agree. The Python
parent's resident pages before the child's exec can contribute to the wait4
high-water mark. Treat small-worker RSS as backend-specific and do not
interpret it as a clean estimate of memory allocated by the benchmark kernel.
The unadjusted values remain in the evidence.
