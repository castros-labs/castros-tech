# castro's tech

> Repair hobby app of the **castros-labs** ecosystem. Android (Flutter) app plus the Tech module of [castro's hub](https://github.com/castros-labs/castros-hub): work orders, clients, parts, stock, payments, offline diagnostics via QR and an **isolated** profit & loss.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Status](https://img.shields.io/badge/status-specification-orange)
![Stack](https://img.shields.io/badge/stack-Flutter%20%2B%20Firebase-02569B)
![Cost](https://img.shields.io/badge/running%20cost-0%E2%82%AC-success)

## What it does

| Area | Highlights |
|---|---|
| **Hoje** | The app opens on today's attention list (ready for pick-up, unpaid, late orders, stalled claims, open test sessions…) and this month's numbers |
| **Work orders** | `WO-0001` numbering (provisional `WO-TMP-xxxx` offline), 8 main states (incl. Aguarda Reparação) + Concluída (cancelled, with reason) and Em Garantia, Kanban per state |
| **Clients & devices** | "Quem recomendou?" on every new client (editable later) with a referrer ranking to thank who brings more clients, accent-insensitive search, WhatsApp/call shortcuts, device history across WOs, GDPR anonymisation after 5 years; the client's **unlock code** (PIN, password or pattern) kept on the device for the next intervention, hidden until "Mostrar" |
| **Parts & stock** | Parts per WO with **order tracking** (pendente de compra → encomendada → rececionada, the WO moves to Aguarda Reparação by itself), suppliers with their own warranty terms (counted from reception), **supplier claims (RMA)** with the mandatory anomaly video, tracking, exceptions up to 30 days after expiry and shipping refunds, shipping-only lines, simple stock with weighted average cost; cancelled WOs: keep parts in inventory or return them to the supplier, with the loss spelled out; consumables & tools in their own tab |
| **Quotes & money** | Free quotes built from part costs: automatic **degressive margin** per part (internal only), manual margins and profiles, gift lines ("oferta"), whole-euro prices and **totals in multiples of 5 €**, a **price book** of reference-shop prices fed by every quote and an automatic adjustment towards a target that is a lower share of the shop's price the dearer the repair (85% → 70%, in brackets), never below 20 € profit, labour 20 € by default. Deposits, payments, refunds. Profit counted on the **delivery date** |
| **Bridge** | Money that passes through personal accounts appears in castros-finance as 1-tap pending items, so the hobby P&L stays here |
| **Diagnostics** | Mandatory test sessions per WO (pairing QR or typed code) → Castro's Test runs offline → CT1 QR imported into the WO. Versions kept, pre/post comparison, manual checklists |
| **Public site** (S2) | Quote requests from the [site](https://github.com/castros-labs/castros-site) become a client and a WO in one tap; clients follow the repair online; one review invite per delivered WO |
| **Documents** | Intake receipt and service summary PDFs, generated offline, shared via WhatsApp/email and copied to Google Drive |

## Documentation

Start at **[docs/README.md](docs/README.md)**.

- Requirements: [US / RF](docs/01-requirements.md) · [Gherkin (quote, cancellation, QR import)](docs/02-gherkin.md) · [Traceability](docs/03-traceability.md)
- Domain: [WO lifecycle](docs/04-domain/wo-lifecycle.md) · [quote, margins & profit](docs/04-domain/pricing-payments-profit.md) · [price book](docs/04-domain/price-references.md) · [parts & stock](docs/04-domain/parts-and-stock.md) · [diagnostics](docs/04-domain/diagnostics.md) · [all](docs/04-domain/)
- [App architecture](docs/05-architecture.md) · [Screens](docs/06-screens.md) · [Seed data](docs/07-seed-data.md) · [Future ideas](docs/README.md#future-ideas)

Global architecture, the Firestore schema (`tech/**`), security rules, the CT1 QR contract and the shared test vectors (`tech-*.json`) live in [`castros-hub`](https://github.com/castros-labs/castros-hub).

## Tech stack

Flutter 3 · Riverpod · go_router · Cloud Firestore (offline) · Firebase Auth (Google) · Drift · WorkManager · mobile_scanner · qr_flutter · pdf · image_picker · file_selector · flutter_local_notifications · Crashlytics.

## Getting started

Flutter 3.50+ (Android SDK, an emulator or a phone) and Node + Java 21 for the Firebase emulators in [castros-hub](https://github.com/castros-labs/castros-hub). Clone castros-hub next to this repository.

```bash
cp dart-defines.example.json env/dev.json        # never commit env/*.json
```

Create `pubspec_overrides.yaml` (git-ignored) to use the shared packages from the castros-hub checkout:

```yaml
dependency_overrides:
  castros_contracts:
    path: ../castros-hub/packages/castros_contracts
  castros_core:
    path: ../castros-hub/packages/castros_core
```

With the overrides, `flutter pub get` rewrites `pubspec.lock` to local path sources. Never commit that change: `git checkout pubspec.lock` before committing.

```bash
# in ../castros-hub
npm install && npm run emulators                 # Auth + Firestore emulators (project demo-castros)

# here
flutter pub get
flutter run --flavor dev --dart-define-from-file=env/dev.json
```

On the sign-in screen, "Conta de teste (emulador)" signs in with any e-mail. Give it the owner claim in castros-hub with `node scripts/admin/set-owner-claim.ts --emulator --email <that e-mail>`, then sign in again.

The `dev` flavor (`pt.castroslabs.tech.dev`, "Tech DEV") and `prod` (`pt.castroslabs.tech`) install side by side. Real Google sign-in needs the Firebase project and its OAuth client (R0 checklist in castros-hub `docs/06-operations/environments.md`).

For a real project, set `USE_EMULATORS` to `"false"` and fill `FIREBASE_API_KEY`, `FIREBASE_APP_ID` and `FIREBASE_MESSAGING_SENDER_ID` in `env/<flavor>.json` from the Firebase console (Project settings > Your apps > the flavor's Android app). No `google-services.json` is needed ([castros_core README](https://github.com/castros-labs/castros-hub/blob/main/packages/castros_core/README.md#configuration)).

Checks: `flutter analyze --fatal-infos`, `dart format --set-exit-if-changed .`, `dart run tool/check_boundaries.dart`.

## Conventions

Trunk-based development, Conventional Commits, SemVer, English code and docs, PT-PT requirements and UI. **No real client, device or brand data** in code, fixtures or screenshots (generic names such as "Cliente A", "Marca A", "Modelo X1").

## License

[MIT](LICENSE) © castros-labs
