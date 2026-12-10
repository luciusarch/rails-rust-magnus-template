# Cloud Smoke concurrency

Matched 10,000-element control cells used two verified Rayon workers in separate processes.

- gvl_held with 1 caller(s): 2692.0 requests/s across 6 requests.
- gvl_held with 2 caller(s): 10977.0 requests/s across 6 requests.
- gvl_released with 1 caller(s): 9931.2 requests/s across 6 requests.
- gvl_released with 2 caller(s): 17334.7 requests/s across 6 requests.

Throughput uses group wall time. This experiment is descriptive and has limited
process replication. The complete WSL caller and size grid is outstanding.
