# Known limitations

- This was remote Debian Codex Cloud with CPython 3.12.14. Local Ubuntu WSL
  Standard (78 configurations, 394 workers, 5,220 observations) and dedicated
  profiles remain blocked. Cloud Standard and Extended were not launched.
- Smoke has limited independent replicates. Its observed variability,
  crossover and resource figures apply to this Cloud task only.
- The reported Ruby sampler design is GVL-biased. Linux wait4 measures
  whole-process resources. Unobserved quotas and capabilities stay unknown.
- Final PR HEAD CI is verified after evidence freeze. The delivery report
  records external CI facts without another evidence-only CI loop.
