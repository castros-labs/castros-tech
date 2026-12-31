# Device unlock code (PIN, password or pattern)

> Requirements: RF-TECH-74…78 · Gherkin: COD-01…07, GAR-01, GAR-02 · Decision: [castros-hub ADR-0010](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0010-device-unlock-code-hobby-scope.md) (supersedes ADR-0009) · Threat T17 in [castros-hub security](https://github.com/castros-labs/castros-hub/blob/main/docs/05-security.md).

Many repairs need the device unlocked: testing after the repair, enrolling a test fingerprint in Castro's Test, checking cameras and calls, and checking a fault on a warranty return. The client's unlock code is kept **on the device record**, so it is ready for the next intervention, hidden on screen until the owner taps "Mostrar".

**Scope: hobby.** The protection is proportionate to a one-person hobby: the code is not encrypted by the app and is not deleted automatically. If the activity ever becomes a business, this decision must be revisited: no digital storage, only a paper note destroyed in front of the client at delivery ([ADR-0010](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0010-device-unlock-code-hobby-scope.md#if-this-becomes-a-business)).

## What is stored

On the device (`devices/{id}.unlockCode`), shared by all WOs of that device:

| Field | Content |
|---|---|
| `type` | `pin`, `password` or `pattern` (a pattern is stored as the dot sequence on a 3 × 3 grid numbered by rows, e.g. `1-5-9-6`: 4 to 9 dots, each one once; a line over a free dot takes it, so 1 → 3 is `1-2-3`) |
| `value` | The code |
| `updatedAt`, `updatedInWo` | When and in which WO it was last confirmed or changed. `updatedInWo` is absent when it was changed on the device page |

Protection that stays in place:

| Control | Detail |
|---|---|
| Access | Firestore rules: owner only (Google encrypts the database at rest) |
| On screen | In the WO device card it is shown as "••••••" until "Mostrar" is tapped; "Ocultar" hides it again; leaving the screen or the app hides it. The "Ainda é este?" question at intake and on warranty shows it directly, because the owner is confirming it with the client. If the app's biometric lock is on (Settings → Segurança), the app is already behind biometrics |
| No copy | No copy button, the field is not selectable (the owner reads it and types it) |
| Never leaves | Not in PDFs, WhatsApp texts, notifications, CSV exports, search results, logs or crash reports |
| Backups | Included like the rest of the data: use the backup passphrase ([castros-hub backups](https://github.com/castros-labs/castros-hub/blob/main/docs/06-operations/backups.md)) |
| Deletion | "Apagar código" at any time; GDPR anonymisation of the client deletes it |

## At intake (new WO)

```mermaid
flowchart TD
  A([Nova WO → equipamento escolhido]) --> B{"Equipamento tem<br/>código guardado?"}
  B -- não --> C["Código de desbloqueio (opcional)<br/>PIN · palavra-passe · padrão · Sem código"]
  B -- sim --> D["Código 482915 · Ainda é este?<br/>(padrão: imagem do desenho)<br/>guardado a dd/MM (WO-0042)"]
  D -- "Sim" --> E[Keep · updatedInWo = this WO]
  D -- "Alterar" --> C
  D -- "Remover" --> F[Delete the code]
  C --> G[Save on the device]
  E & F & G --> H([Continue the intake])
```

The question shows the code **right away** (no extra tap): a PIN or password as text, a **pattern as an image** of the 3 × 3 grid with the path drawn, numbered dots and the starting dot highlighted (rendered by the app; nothing is stored as an image). The intake receipt says "Código de desbloqueio fornecido: Sim/Não", never the code.

## In the WO

The device card shows "Código: •••••• · Mostrar" with "Alterar" and "Apagar". The same card exists in the Hub (Tech module), with the same behaviour. The Hub replaces or deletes only the code that the owner saw: if another device changed it meanwhile, it refuses and says so.

## Warranty returns

When a WO goes to **Em Garantia**, or a new WO is opened for a device flagged "Possível garantia", the app asks: **"É necessário o código de desbloqueio para verificar a anomalia?"**

| Answer | Effect |
|---|---|
| Sim, with a code already stored | Shows the code right away (text or pattern image) with "Ainda é este?" (Sim · Alterar; in the Hub also Remover) |
| Sim, without a code | Asks for the code (same form as at intake) |
| Não | Nothing is asked; the answer is recorded in the WO history ("Código de desbloqueio não necessário para verificar a anomalia.") |

Supplier warranty claims and their mandatory video are in [suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md#claims-rma).

## Castro's Test link

When the Castro's Test biometric test offers "Configurar" ([test-runners](https://github.com/castros-labs/castros-test/blob/main/docs/04-domain/test-runners.md)), the owner reveals the code here to unlock the device and enrol a test fingerprint or face. Castro's Test itself never receives the code.
