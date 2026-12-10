# Correctness and artifact isolation

- production SHA-256 `bf7d958263a526d491fdf9efdb8290f79b07dbe11e78e380223392e970c97edb`.
- control SHA-256 `7b40ea87702cf9157944c64ff6a198cb02c2b51fd0f5fd29fb7ebd1361224d9c`.
- rust SHA-256 `458460a42536f859b6b7de8d32b5d2f7146200ac4de0bee58e95465652fbe255`.

The exact oracle, signed golden fixtures, overflow and invalid inputs are covered by the executed adapter suite. Production exposes only its two expected methods; RR-002 and RR-003 hooks were absent. Both GVL control arms use the same separately hashed artifact. See [validation logs](validation-report.md).
