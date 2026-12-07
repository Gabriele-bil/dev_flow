# Instinct Schema (`.devflow-instincts.yaml` / `.devflow-instincts.shared.yaml`)

| Field | Type | Notes |
| --- | --- | --- |
| `id` | string | Lowercase slug from trigger (max 50 chars) |
| `trigger` | string | Concrete condition (`when ...`) |
| `action` | string | Imperative rule (1–3 sentences, specific symbol/file names) |
| `domain` | string | Area/stack (`flutter`, `typescript`, `devflow`, `general`, `backprop-*`) |
| `confidence` | float | `0.0–1.0` (default `0.75` manual, `0.50` auto, `≥0.85` promote threshold) |
| `scope` | enum | `local` (`.devflow-instincts.yaml`) or `team` (`.devflow-instincts.shared.yaml`) |
| `evidence` | string | `manual`, `auto:<feature>`, or observation source |
| `ts` / `promoted_at` | ISO-8601 | Creation / promotion timestamps |
| `contested` | bool | Auto-set on churn revert/decay (`⚠` warning) |
| `cause_key` | string | Optional (`test:<file>`, `rule:<id>`, `layer:<name>`, `gap:<family>:<slug>`) |
| `check_cmd` | string | Optional Rigor shell check command |
| `ratchet_max` | int | Optional violation ceiling (`0` = zero tolerance) |
