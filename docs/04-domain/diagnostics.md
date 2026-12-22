# Diagnostics: test sessions, QR import, versions, comparison and checklists

> Requirements: RF-TECH-40…50, 72, 73 · Gherkin: QR-01…16 · Global flow: [castros-hub seq-diagnostic-qr](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-diagnostic-qr.md) · Vectors: `qr-codec.json`, `tech-comparison.json`.

## Test sessions

Every test made with Castro's Test or `/check` belongs to a **test session** of a WO, including the ones that fail or are cancelled. A WO can have any number of sessions (pre, post, re-tests). Pairing is mandatory in Castro's Test, so every report comes back with the session token.

| Item | Value |
|---|---|
| Storage | `tech/main/testSessions/{token}` = `{woId, seq, phase, status, createdAt, closedAt, diagnosticId, cancellation, linkedManually}` |
| Token | `CTP1:{token}`: 12-char opaque token `[A-Za-z0-9_-]`, no WO number or personal data. Shown as a QR and as a typed code in groups of 4 (`k3J9-xQ2m-Lp_A`) |
| Number | `seq` = `#1`, `#2`… per WO (`workOrders/{id}.testSessionCount` via `increment()`) |
| Phase | Suggested from the WO status: `pre` before `repairing`, `post` from `repairing` on; editable |
| Open session | "Nova sessão de teste" when one is already open offers "Mostrar sessão aberta #n" (same token, e.g. after the app on the device crashed) or "Nova sessão" |
| Lifetime | No expiry while open. Single use: it closes on import or cancellation. Open ≥ 24 h → alert `testSessionOpen` |
| Checklists | Running a manual checklist creates a session already `imported` (`source: checklist`) |

```mermaid
stateDiagram-v2
  [*] --> open: Nova sessão de teste (QR + code)
  open --> imported: report QR imported (completed session)
  open --> cancelledInTest: cancellation QR imported (x = rc, rt)
  open --> cancelledInTech: Cancelar sessão in the Tech (reason required)
  imported --> [*]
  cancelledInTest --> [*]
  cancelledInTech --> [*]
  note right of open
    alert testSessionOpen after 24 h
  end note
```

| Cancellation reason | Castro's Test (`x.rc`) | Tech |
|---|---|---|
| 1 Cliente desistiu / levou o equipamento | ✓ | ✓ |
| 2 Equipamento desligou ou ficou sem bateria | ✓ | ✓ |
| 3 A app fechou ou bloqueou | ✓ | ✓ |
| 4 Perfil, modo ou WO errado | ✓ | ✓ |
| 5 Outro (text required) | ✓ | ✓ |
| 6 Relatório não lido | — | ✓ |

The reason text (≤ 60 characters) is stored with `cancellation = {source: test | tech, reasonCode, reasonText, cancelledAt}`. A cancellation in the Tech also writes an audit entry. Sessions are never deleted (except by the GDPR anonymisation of the WO).

## Import pipeline (Tech)

```mermaid
flowchart TD
  A([Scan]) --> B["Decode + validate<br/>(contract CT1, see castros-hub)"]
  B -- invalid --> X[/Reject, nothing written/]
  B -- ok --> C{"sha256 of raw QR already in this WO?"}
  C -- yes --> X2[/"Já importado"/]
  C -- no --> D{"catalog version cv in cache?"}
  D -- no --> D1["Fetch testCatalog/published/versions/cv"] --> D
  D -- yes --> E["Resolve index → code, name, kind"]
  E --> F{"testSessions/{pt}?"}
  F -- open --> G["WO + session #n + phase"]
  F -- closed --> G2["Warn 'sessão já fechada'<br/>offer: new session of the same WO"]
  F -- unknown --> H["Sync, then pick WO<br/>create session (linkedManually)"]
  G --> I{"cancellation block x?"}
  G2 --> I
  H --> I
  I -- no --> P["Preview: totals, failures, notes, battery"]
  I -- yes --> PC["Preview: 'Sessão cancelada no teste' + reason<br/>results recorded until then"]
  P --> J["Batch: diagnostics/{id} {source: qr, outcome: completed, phase, results, rawQr, sha256, testSessionId}<br/>activeDiagnostics.{phase} = id · supersedesId<br/>testSessions/{pt}: imported, diagnosticId<br/>testCatalog/stats/months/{month}: increment"]
  PC --> JC["Batch: diagnostics/{id} {outcome: cancelled, cancellation}<br/>activeDiagnostics unchanged<br/>testSessions/{pt}: cancelledInTest<br/>testCatalog/stats/months/{month}: sessionsCancelled + 1"]
```

Stored results keep **both** `index` and `code`, so they stay readable even if a future catalog renames a test.

## Versions

Each import (or checklist run) is a new diagnostic document. The newest **completed** one of each phase becomes `activeDiagnostics.{phase}`; cancelled reports are kept for history only. The owner can mark an older version as active. The PDF uses the active ones.

## Pre/post comparison

Rows are matched by **test code** (codes are stable across catalog versions). Only completed diagnostics are compared:

| Class | Rule | Colour |
|---|---|---|
| `improved` | pre Falhou → post Passou | green |
| `regressed` | pre Passou → post Falhou | red |
| `unchangedPass` | Passou → Passou | neutral |
| `unchangedFail` | Falhou → Falhou | amber |
| `newInPost` | only in post | neutral |
| `missingInPost` | only in pre | grey |
| `other` | combinations with Ignorado / Não aplicável | grey |

Vector (`tech-comparison.json`): Touch grid and Proximity improved, Rear camera regressed, Speaker and Battery unchanged OK, NFC not applicable in both (other), Bluetooth only in pre, Wi-Fi only in post. The summary reads **2 melhorias · 1 regressão**.

## Manual checklists (consoles, desktops, smartwatches, others)

- They come from the **published catalog**: tests with platform `tech` and profiles `CONSOLE`, `DESKTOP`, `SMARTWATCH` and `OTHER` (seed v1 in [`test-catalog.example.json`](https://github.com/castros-labs/castros-hub/blob/main/contracts/examples/test-catalog.example.json)).
- Each step is marked Passou / Falhou / Não aplicável, with an optional note (≤ 40 chars, the same limit as the QR).
- Saved as a diagnostic with `source: checklist`, `platform: tech` and the catalog version used. Versions, comparison and PDF work exactly as for QR reports.
- The profile is suggested from the device category: Consola → `CONSOLE`; Desktop → `DESKTOP`; Smartwatch → `SMARTWATCH`; Acessório or Outros → `OTHER`. Phones, tablets and laptops use Castro's Test or `/check`.
