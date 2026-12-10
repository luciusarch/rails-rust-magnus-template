# ADR 0008 — Reproducible benchmark methodology

Use shared canonical i64 bytes and an independent arbitrary-precision oracle.
Preserve checked semantics across languages and compare kernel, API, FFI
and cold startup in their own scopes. Use fresh processes, fixed experiment
cells and profile deadlines. Freeze the methodology at the source revision.

**Consequence.** A reduced or filtered run is exploratory, and CI Smoke
establishes integration only. Performance acceptance requires the documented
Ubuntu WSL Standard run. See [methodology](../benchmark-methodology.md).
