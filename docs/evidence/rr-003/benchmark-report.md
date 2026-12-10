# RR-003 benchmark report

**Smoke / complete** · `a164e8e764ee72acd94089e5d0e526e1fe93511b`

Debian GNU/Linux 13 (trixie), x86_64, AMD EPYC 9V74 80-Core Processor.

Only correct and attributed measured requests enter the tables. Warm-ups and failed workers remain in JSON.
The p95 is descriptive. Concurrent requests share a process; process medians remain separate in the raw summaries.
Missing configurations have no plotted point. Smoke sample sizes do not support strong p95 claims.

| Adapter | Scope | Elements | Workers | Callers | Processes | Samples | Median ns | p95 ns | CV |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ffi | cold | 10000 | 1 | 1 | 5 | 5 | 56767793.0 | 60545221.0 | 8.09% |
| ffi | concurrent | 10000 | 2 | 1 | 1 | 6 | 76250.0 | 104907.8 | 19.33% unstable |
| ffi | concurrent | 10000 | 2 | 2 | 1 | 6 | 123686.0 | 211623.5 | 44.78% unstable |
| ffi | ffi | 100 | 1 | 1 | 1 | 6 | 11722.5 | 18580.2 | 67.76% unstable |
| ffi | ffi | 1000 | 1 | 1 | 1 | 6 | 15112.5 | 23229.8 | 23.50% unstable |
| ffi | ffi | 10000 | 1 | 1 | 1 | 6 | 249846.0 | 267590.5 | 6.86% |
| gvl_held | concurrent | 10000 | 2 | 1 | 1 | 6 | 273942.0 | 686815.5 | 58.07% unstable |
| gvl_held | concurrent | 10000 | 2 | 2 | 1 | 6 | 75999.0 | 132875.5 | 35.39% unstable |
| gvl_released | concurrent | 10000 | 2 | 1 | 1 | 6 | 98668.5 | 111846.5 | 12.07% unstable |
| gvl_released | concurrent | 10000 | 2 | 2 | 1 | 6 | 99414.5 | 108883.8 | 13.86% unstable |
| python_api | api | 100 | 1 | 1 | 1 | 6 | 13140.0 | 14036.0 | 3.61% |
| python_api | api | 1000 | 1 | 1 | 1 | 6 | 128854.0 | 147971.0 | 7.81% |
| python_api | api | 10000 | 1 | 1 | 1 | 6 | 1753746.5 | 2575596.2 | 24.94% unstable |
| python_api | cold | 10000 | 1 | 1 | 5 | 5 | 32491152.0 | 84589667.8 | 70.53% unstable |
| python_kernel | kernel | 100 | 1 | 1 | 1 | 6 | 5914.0 | 6151.5 | 2.61% |
| python_kernel | kernel | 1000 | 1 | 1 | 1 | 6 | 57497.0 | 58618.0 | 1.40% |
| python_kernel | kernel | 10000 | 1 | 1 | 1 | 6 | 624801.0 | 707167.2 | 7.54% |
| ruby_api | api | 100 | 1 | 1 | 1 | 6 | 30902.0 | 384396.2 | 164.03% unstable |
| ruby_api | api | 1000 | 1 | 1 | 1 | 6 | 401745.0 | 1033786.8 | 56.64% unstable |
| ruby_api | api | 10000 | 1 | 1 | 1 | 6 | 3841800.0 | 3998423.8 | 2.58% |
| ruby_api | cold | 10000 | 1 | 1 | 5 | 5 | 55283973.0 | 98987538.0 | 38.03% unstable |
| ruby_api | concurrent | 10000 | 1 | 1 | 1 | 6 | 3943273.5 | 4383191.2 | 7.06% |
| ruby_api | concurrent | 10000 | 1 | 2 | 1 | 6 | 3842466.5 | 4064631.2 | 4.04% |
| ruby_kernel | kernel | 100 | 1 | 1 | 1 | 6 | 8608.0 | 14181.2 | 30.59% unstable |
| ruby_kernel | kernel | 1000 | 1 | 1 | 1 | 6 | 83005.0 | 99763.2 | 10.46% unstable |
| ruby_kernel | kernel | 10000 | 1 | 1 | 1 | 6 | 891107.0 | 937652.2 | 3.02% |
| rust_rayon | cold | 10000 | 1 | 1 | 5 | 5 | 1643065.0 | 2174569.6 | 24.74% unstable |
| rust_rayon | kernel | 100 | 1 | 1 | 1 | 6 | 6905.0 | 8801.2 | 13.24% unstable |
| rust_rayon | kernel | 1000 | 1 | 1 | 1 | 6 | 7406.5 | 7728.5 | 2.95% |
| rust_rayon | kernel | 10000 | 1 | 1 | 1 | 6 | 12524.0 | 63791.2 | 117.00% unstable |
| rust_rayon | kernel | 10000 | 2 | 1 | 1 | 6 | 18593.0 | 76920.5 | 90.65% unstable |
| rust_serial | cold | 10000 | 1 | 1 | 5 | 5 | 1519128.0 | 2790143.8 | 38.79% unstable |
| rust_serial | kernel | 100 | 1 | 1 | 1 | 6 | 70.5 | 87.5 | 10.98% unstable |
| rust_serial | kernel | 1000 | 1 | 1 | 1 | 6 | 461.0 | 498.5 | 4.67% |
| rust_serial | kernel | 10000 | 1 | 1 | 1 | 6 | 4541.5 | 4569.2 | 0.34% |

## Comparisons

- 100 elements · 2.636× · Ruby API / FFI (one caller), unstable
- 1,000 elements · 26.58× · Ruby API / FFI (one caller), unstable
- 10,000 elements · 15.38× · Ruby API / FFI (one caller)
- Observed adjacent sign-change brackets: none.
- Variability makes crossover conclusions inconclusive.
- 100 elements · sequential / Rayon-1 median 0.01021×.
- 1,000 elements · sequential / Rayon-1 median 0.06224×.
- 10,000 elements · sequential / Rayon-1 median 0.3626×.
