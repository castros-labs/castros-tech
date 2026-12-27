# Documents (PDF)

> Requirements: RF-TECH-35…39 · Model: [`wo-document.schema.json`](https://github.com/castros-labs/castros-hub/blob/main/contracts/wo-document.schema.json) · Examples: `contracts/examples/wo-document.*.example.json`.

## Two documents

| | Comprovativo de Receção (`intakeReceipt`) | Resumo de Reparação / Comprovativo de Serviço (`serviceSummary`) |
|---|---|---|
| When | Optional, at intake or later | From `ready` on, with the final price and the resolution written. Offered at delivery. Never on a cancelled WO |
| Header | Logo, phone and site of the owner (optional), issue date, WO number (provisional allowed) | The same, with the final number |
| Body | Client + contact, device (brand, model, SN if any), reported problem, visible damage, "Código de desbloqueio fornecido: Sim/Não" (**never the code**), **conditions** | Client + contact, device, problem/diagnosis, **resolution**, **parts at client price** (description, qty, unit price; gifts as "Oferta · 0,00 €"), **shipping**, **labour**, subtotal, **total**, paid, due, repair warranty until, optional diagnostics table (single or pre/post) |
| Footer | "Documento informativo sem valor fiscal." + privacy notice | **"Documento informativo sem valor fiscal — não serve de fatura"** (fixed by the schema) |

The phone, the site and the conditions are written in Definições → Documentos (`tech/main.documents`), never in the code. Default intake conditions are in [seed data](../07-seed-data.md#intake-conditions).

**Costs of the summary:** the parts are those of the approved quote, at client price. The labour is what is left of the final price after the parts and the shipping, so the total always adds up; when it is negative it shows as "Desconto".

## Generation pipeline (same model, two renderers)

```mermaid
flowchart LR
  WO[(WO + quote + payments<br/>+ active diagnostics)] --> M["DocumentRules.build<br/>(domain, pure)"]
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
- **Versions:** each generation is version + 1. Seeing or sharing it again without changes uses the same version. When what it says about the repair changes, it is "desatualizado": the hash of the model without the issue date, the issuer, the conditions and whether a code was given. So a change in the Settings does not touch the ones already made. Older versions stay in the Drive.
- **"Código fornecido":** Sim when the code of the device was stored or confirmed in this WO, or on or after its reception day.
- **Provisional number:** the PDF can be generated and shared offline. When the final number is assigned, the document is regenerated as a new version and only that one goes to Drive (RF-HUB-18).
- **Never internal data:** the model has no cost, margin or profit field (`additionalProperties: false`), so a renderer cannot leak them. A unit test asserts that the generated PDF text contains no cost value of the WO.
- **Money formatting:** `pt-PT`, `1 234,56 €`. Totals are verified by the schema tools (subtotal = parts + shipping; total = subtotal + labour).
