# Performance tuning evidence

Compare the same fixture, caller count and measurement scope on the intended
host. Review the process replicates and CV before acting on ratios. A larger
Rayon pool consumes CPU shared with Ruby callers, so review group throughput
and CPU/RSS alongside request latency. Kernel and FFI timings have different
boundaries and their median difference cannot establish exact bridge cost.

RR-003 does not choose a new production default. Revisit any proposal for
worker counts or crossover-based dispatch once local Standard and profiling
evidence is available, with an explicit host and workload description.
