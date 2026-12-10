# Dedicated RR-003 profiling

Run the dedicated profile separately after validating the local Standard
campaign. The launcher verifies Ubuntu WSL, the pinned interpreters and the
build hashes. It uses a 100,000-element fixture and three-second sustained
workers. Python, Ruby and Rust serial use one caller. Rayon and production FFI
use two Rayon workers.

- Python cProfile output accompanies separate cumulative and self-time
  summaries. Ruby records attempted and usable backtrace samples at a
  requested 10 ms interval. The Ruby sampler needs the GVL and sees Ruby
  frames only, so it underrepresents execution that prevents it from sampling.
- Linux process CPU ticks and RSS use approximately 25 ms sampling, with
  lifetime wait4 CPU and peak RSS alongside. GC counters record activity
  before and after the instrumented worker where available.
- GNU time runs independently as an accounting cross-check if installed.
  Optional perf counters require executable availability and a successful
  permission probe. Unsupported counters stay absent. Never change kernel
  security settings to enable profiling.
- Raw cProfile may embed filesystem paths. Keep it in controlled storage and
  share a durable hash-verified reference or a reviewed capture. Sanitized
  profile tables include only shortened file labels. No profiling output
  contributes to primary benchmark statistics.
