# ADR 0009 — Benchmark schema and reporting

Use JSON schema v1.0.0 with an explicit standard-library structural and semantic
validator, dataset and artifact joins, and exact decimal strings for unsafe
JSON integers. Persist observations before reporting. Recompute statistics
and independently regenerate CSV, Markdown and SVG from the validated data.

**Consequence.** Failed records stay visible, and missing cells lack chart
points. Chart and format fixes can regenerate from the original raw records.
