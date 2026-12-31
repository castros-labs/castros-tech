# Clients, devices and GDPR

> Requirements: RF-TECH-01…05, RF-TECH-56…58, RF-TECH-77, RF-TECH-87…89, 97 · Vectors: `tech-referrals.json`, `phone-numbers.json` · Contract: `tech-setup.schema.json`. Device unlock codes: [device-passcode.md](device-passcode.md). Privacy context: [castros-hub security §4](https://github.com/castros-labs/castros-hub/blob/main/docs/05-security.md#4-privacy-and-gdpr-repair-clients).

## Clients

| Field | Rule |
|---|---|
| `name` | Required. `nameNormalized` = NFD without accents, lower-case, collapsed spaces (same function as the finance categoriser) |
| `phoneE164` | Optional. `normalizePhone` of `castros_contracts` (vector `phone-numbers.json`): 9 digits starting with 2, 3 or 9 get `+351`, `00` becomes `+`, any other number needs its country code. Used for `wa.me/` and `tel:` |
| `email`, `notes` | Optional |

**Duplicate warning** when creating: same `nameNormalized`, **or** same `phoneE164`. The owner can open the existing client or create a new one anyway.

**Search** runs on the clients kept on the phone, or in the browser: every word of the query must be in `nameNormalized`, or its digits in the phone.

**Deleting** is for mistakes: a client that never had a WO and recommended nobody, or a device that never had a WO. The server is asked, so it needs a connection. The client takes its devices along, in the same batch, with `tech/main.lastDeletionAt` and an audit entry without names. The Hub does the same in one transaction. A client with repairs is anonymised instead (below).

## Referrals ("Quem recomendou?")

Many clients arrive by recommendation. Recording it gives statistics and, later, a way to thank the people who bring the most clients.

| Field (`client.referral.answer`) | Rule |
|---|---|
| `source` | `client` (pick an existing client), `person` (someone who is not a client: free-text name), `socialMedia`, `search`, `businessCard`, `site`, `walkIn`, `returning`, `other` (free text), `unknown` |
| `referredByClientId` | Required for `client`; cannot be the client itself |
| `referredByName`, `note` | Free text for `person` / `other` |
| `referral.recordedAt`, `referral.history[]` | When the answer was set; every later change is appended (`{at, from, to}`, the last 50) |

The number of recommendations is **counted from the answers**. There is no stored counter: two devices changing the same client could leave it wrong, and the app already has every client on the phone.

```mermaid
flowchart TD
  A([Novo cliente]) --> B["Quem recomendou os seus serviços?<br/>(asked once, can be skipped → Não sabe)"]
  B --> C{"Resposta"}
  C -- "Um cliente" --> D["Search clients · pick one"]
  C -- "Outra pessoa" --> E["Name (free text)"]
  C -- "Redes sociais / pesquisa / cartão / site / montra / outro" --> F[Source only]
  C -- "Não sabe" --> G[unknown]
  D & E & F & G --> H([Client saved])
  H -. "later: client remembers" .-> I["Ficha do cliente → Recomendado por → Alterar<br/>history kept · counts for the new referrer"]
```

**Statistics** (vector `tech-referrals.json`): direct referrals only (no chains), per referrer: referred clients, their delivered WOs (also while one is back in warranty), revenue and profit; ties by revenue. A deleted referrer still counts, as "Cliente eliminado". The Hoje screen shows the new clients of the month (by the day their card was created), how many came by a client or another person, and the top referrer among the new clients of the year. "Boca a boca" share = (client + person) / clients with a known source.

| Vector | Referred clients | Delivered WOs | Revenue | Profit |
|---|---|---|---|---|
| Cliente A | 2 | 3 | 260,00 € | 87,67 € |
| Cliente E | 1 | 1 | 30,00 € | 23,00 € |
| Cliente B | 1 | 0 | 0,00 € | 0,00 € |

Boca a boca: 5 of 6 clients with a known source = **83,3%**. When Cliente F later says Cliente A recommended them, Cliente A goes to 3 referred clients and the share to 85,7%.

**Thanking referrers**: the client card shows "Recomendações: 3" and "Registar agradecimento" (date + what was given, e.g. "desconto de 10 € na próxima reparação"), kept in `client.referralRewards[]` so the owner knows who was already thanked.

## Devices

`clientId`, `category`, `brand`, `model`, `serialOrImei`, `notes`, `unlockCode` ([device-passcode.md](device-passcode.md)). The category is required, and so is a brand or a model, to recognise it in a list. A device always belongs to the same client. The WO keeps a `deviceSnapshot`, so later edits to the device do not rewrite old PDFs.

The device history shows all its WOs. A delivered WO whose `repairWarranty.until` has not passed is flagged "Possível garantia" on the device and when a new WO is opened for it. The number of WOs of a client and the date of the last one are counted from the WOs, never stored. A client or a device with WOs cannot be deleted.

## Anonymisation (Hub only)

```mermaid
sequenceDiagram
  autonumber
  actor O as Owner
  participant HUB as Hub (Tech module)
  participant FS as Firestore
  participant D as Google Drive

  O->>HUB: Clientes → "Rever clientes inativos"
  HUB->>FS: clients whose last WO is older than today − 5 years
  HUB->>FS: exclude clients with open WOs (status not delivered/closed)
  HUB-->>O: List (name, last WO, number of WOs)
  O->>HUB: Select → "Anonimizar" → type ANONIMIZAR
  loop each client (batched, ≤ 400 writes per batch)
    HUB->>FS: client {name: "Cliente anonimizado", phoneE164/email/notes deleted, anonymizedAt}
    HUB->>FS: devices of client {serialOrImei, notes and unlockCode deleted}
    HUB->>FS: workOrders of client {clientSnapshot: {name: "Cliente anonimizado"}, deviceSnapshot.serialOrImei deleted}
    HUB->>FS: public project: delete publicTracking of those WOs (publicTrackingIds) and their unused review invites
    HUB->>D: delete PDFs of those WOs (intake receipt, service summary)
    HUB->>FS: documents {file: null, deletedForGdprAt}
  end
  HUB->>FS: audit entry {action: anonymize, targetPath: tech/main/clients/{id}, summary: "n WOs"}
  HUB-->>O: "n clientes anonimizados"
```

| Kept | Removed |
|---|---|
| WO dates, status, category, brand/model, problem/resolution text, prices, parts, payments, photos of the device, diagnostics, referral links between clients (for statistics) | Client name, phone, email, notes, free-text referral names and reward notes; device serial/IMEI; device unlock code; generated PDFs (they contain personal data); public tracking documents of the site |

Free-text fields (problem, resolution, notes) must not contain client names. The UI hint says "Não escrever dados pessoais neste campo".
