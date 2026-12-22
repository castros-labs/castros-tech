# CLAUDE.md — castros-tech

Talk to the owner in **European Portuguese (PT-PT)**. Code, comments, commit messages and READMEs are in English. UI strings are in PT-PT.

## What this repo is

- **Castro's Tech**: Flutter (Android) app for the repair hobby: work orders (WO), clients, devices, quotes, parts and suppliers, RMA, stock, isolated accounting, diagnostics QR import, PDFs.
- It uses the same layers as castros-finance (`docs/05-architecture.md` lists only the differences).
- Shared code comes from two packages in `castros-hub/packages` ([ADR-0011](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0011-shared-dart-packages.md)):
  - `castros_contracts`: generated models, `Money`, CT1 codec, CTP1 pairing.
  - `castros_core`: Firebase init, sign-in + owner gate, biometric lock, `FLAG_SECURE`, Drive queue, theme.
  - Locally, a git-ignored `pubspec_overrides.yaml` points to `../castros-hub/packages/…`. Fix shared code in the package, never by copying it here.
- **The documentation is the specification.** If code and docs disagree, ask the owner; when the decision changes, the docs change in the same PR.

## Where to look (read only what the current slice needs)

| Topic | File |
|---|---|
| User stories and RF-TECH-xx | `docs/01-requirements.md` |
| Gherkin scenarios | `docs/02-gherkin.md` |
| Business rules: WO lifecycle, pricing, parts, suppliers and RMA, diagnostics, PDFs, unlock code, referrals, dashboards | `docs/04-domain/` |
| Source layout and boundaries | `docs/05-architecture.md` |
| Screens | `docs/06-screens.md` |
| Seed data for development | `docs/07-seed-data.md` |
| Reference figures for pricing, warranty and referrals | `../castros-hub/contracts/test-vectors/tech-*.json` (the expected results) |
| Release order and approach, schema, rules, ADRs | `../castros-hub/docs/` |

## How we work

1. Releases in order **R0 → R6**, one slice (a few RFs) per session.
2. Start every slice in **plan mode**: read the RFs, Gherkin and domain docs of the slice, propose the plan, and wait for the owner's OK before writing code.
3. Implement until it **builds and opens on the emulator**. `flutter analyze` must be clean.
4. **No automated tests during the slices.** Everything is tested in the **Grande teste final** after R6. Do not add test files unless the owner asks.
5. One PR per slice, small commits, Conventional Commits. List the RF ids in the PR description.
6. **Never `git push`, deploy or publish without asking.**

## Rules that are never broken

- **Money is integer cents**, rounding **half-even**. Part prices round up to the whole euro, quote totals are multiples of 5 €, and the competitor target uses the bracketed rule. Follow `docs/04-domain/pricing-payments-profit.md` exactly; do not "simplify" it.
- **Margins, costs and profit are never shown to the client.** PDFs and anything the client sees use client prices only.
- **Device unlock code**: stored on the device record and hidden until "Mostrar". It cannot be copied and never appears in PDFs, exports or logs ([ADR-0010](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0010-device-unlock-code-hobby-scope.md)).
- **Never import anything from castros-finance.** Money reaches Finance only through `bridge/` events built from the contracts, with deterministic IDs.
- **Generated models are never edited by hand.** Change the schema in castros-hub and regenerate.
- **Secrets and config** only in the git-ignored `env/*.json` (from `dart-defines.example.json`), `key.properties` and keystores. Never read, print or commit them.
- **No real client data** until the final test passes. Use `docs/07-seed-data.md`: anonymised clients, "Loja A/B" reference shops, "Correio registado".
- **0 €/month**: Firebase Spark only.
- **Design**: minimalist, simple and intuitive, following [`castros-hub/brand/README.md`](https://github.com/castros-labs/castros-hub/blob/main/brand/README.md) (logo, black `#050505` and white, Inter, WCAG AA).

## Commands

| What | Command |
|---|---|
| First setup | `cp dart-defines.example.json env/dev.json` · create the git-ignored `pubspec_overrides.yaml` (see README) · Flutter is at `C:\Users\Thinkpad\dev\flutter\bin` |
| Dependencies | `flutter pub get` |
| Run (dev) | `flutter run --flavor dev --dart-define-from-file=env/dev.json` |
| Analyze | `flutter analyze --fatal-infos` · `dart format --set-exit-if-changed .` · boundaries: `dart run tool/check_boundaries.dart` |
| Emulators | in `../castros-hub`: `npm run emulators`; owner claim: `node scripts/admin/set-owner-claim.ts --emulator --email <e>` |
| Build APK (prod) | `flutter build apk --flavor prod --dart-define-from-file=env/prod.json` |
