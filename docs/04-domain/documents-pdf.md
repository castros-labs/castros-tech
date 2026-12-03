# Documents (PDF)

> Requirements: RF-TECH-35…39 · Model: [`wo-document.schema.json`](https://github.com/castros-labs/castros-hub/blob/main/contracts/wo-document.schema.json) · Examples: `contracts/examples/wo-document.*.example.json`.

## Two documents

| | Comprovativo de Receção (`intakeReceipt`) | Resumo de Reparação / Comprovativo de Serviço (`serviceSummary`) |
|---|---|---|
| When | Optional, at intake | At delivery (or any time after `ready`) |
| Header | Logo, issue date, WO number (provisional allowed) | Logo, issue date, WO number |
| Body | Client + contact, device (brand, model, SN if any), reported problem, visible damage, "Código de desbloqueio fornecido: Sim/Não" (**never the code**), **conditions** | Client + contact, device, problem/diagnosis, **resolution**, **parts at client price** (description, qty, unit price; gifts as "Oferta · 0,00 €"), **shipping**, **labour**, subtotal, **total**, paid, due, repair warranty until, optional diagnostics table (single or pre/post) |
| Footer | "Documento informativo sem valor fiscal." + privacy notice | **"Documento informativo sem valor fiscal — não serve de fatura"** (fixed by the schema) |

Default intake conditions are in [seed data](../07-seed-data.md#intake-conditions).

## Generation pipeline (same model, two renderers)

```mermaid
flowchart LR
  WO[(WO + parts + payments<br/>+ active diagnostics)] --> M["buildWoDocument()<br/>(domain, pure)"]
  M --> V{valid against<br/>wo-document.schema.json?}
  V -- no --> E[/Show missing fields/]
  V -- yes --> R1["Flutter: package pdf<br/>(app, offline)"]
  V -- yes --> R2["Hub: @react-pdf/renderer"]
  R1 & R2 --> F["WO-0042_resumo_v2.pdf<br/>embedded TTF (Inter): € ç ã õ"]
  F --> S[Share sheet: WhatsApp · email · print]
  F --> Q[Upload queue → Tech/WO/WO-0042/]
  Q --> DOC["documents/{id} {kind, version, numberAtGeneration, file}"]
```

- **Visual parity:** golden/snapshot tests render both example JSONs in both stacks. Layout differences above the threshold fail CI.
- **File name:** `{number}_{rececao|resumo}_v{version}.pdf`.
- **Versions:** each generation is version + 1. Editing the WO afterwards marks the document "desatualizado" (the hash of the input model changed).
- **Provisional number:** the PDF can be generated and shared offline. When the final number is assigned, the document is regenerated as a new version and only that one goes to Drive (RF-HUB-18).
- **Never internal data:** the model has no cost, margin or profit field (`additionalProperties: false`), so a renderer cannot leak them. A unit test asserts that the generated PDF text contains no cost value of the WO.
- **Money formatting:** `pt-PT`, `1 234,56 €`. Totals are verified by the schema tools (subtotal = parts + shipping; total = subtotal + labour).
