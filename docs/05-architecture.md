# App architecture — castro's tech (Flutter)

> Same template and layering as [castros-finance](https://github.com/castros-labs/castros-finance/blob/main/docs/05-architecture.md) (presentation → application → domain; data implements the interfaces). This document covers the Tech-specific components.

## Components

```mermaid
flowchart TB
  subgraph presentation["presentation"]
    BENCH["Bancada (Kanban / list)"]
    WOUI["WO detail tabs"]
    SCAN["QR scanner screen"]
    PAIR["Pairing QR screen"]
  end
  subgraph application["application (use cases)"]
    UC1["CreateWorkOrder · AssignFinalNumber · ChangeStatus"]
    UC2["AddPart · ConsumeStock · RecordPayment · RecordOverhead"]
    UC3["ImportDiagnostic · RunChecklist · CompareDiagnostics"]
    UC4["GenerateDocument · ShareDocument"]
  end
  subgraph domain["domain (pure Dart)"]
    D1["WoStateMachine · Numbering"]
    D2["PricingEngine (margin, gifts, 5 € totals, competitor step) · CancellationLoss · PaymentStatus · Profit"]
    D3["StockAverage · SupplierWarranty · RepairWarranty"]
    D4["Ct1Codec (Base45, CRC32, inflate) · PayloadValidator · Comparison"]
    D5["DocumentRules (contract model, versions) · PhotoRules · InvoiceRules"]
    D6["AlertRules"]
  end
  subgraph data["data / infrastructure"]
    TW["TechWriter (batch builder)"]
    REPO["Firestore repositories (generated contracts)"]
    BR["BridgeProducer"]
    CAT["CatalogCache (published versions)"]
    PDF["PdfRenderer (package pdf + embedded TTF)"]
    DRV["DriveUploads (castros_core: Drift + WorkManager) · FileTarget"]
    NOTIF["AlertScheduler"]
    SITE["PublicSiteGateway (second Firebase app)"]
    CAM["mobile_scanner · qr_flutter"]
  end
  BENCH & WOUI --> UC1 & UC2
  SCAN --> UC3
  PAIR --> UC3
  WOUI --> UC4
  UC1 & UC2 & UC3 & UC4 --> domain
  UC1 & UC2 --> TW
  TW --> BR
  UC3 --> CAT
  UC4 --> PDF --> DRV
  UC1 & UC2 --> NOTIF
  SCAN --> CAM
  PAIR --> CAM
  UC1 --> SITE --> FSP[("Firestore, public project")]
  TW & REPO & CAT --> FS[("Firestore offline cache")]
```

## Reference data (clients, devices, settings)

- `TechStore` extends `DomainStore` of `castros_core` ([README](https://github.com/castros-labs/castros-hub/blob/main/packages/castros_core/README.md)): the phone keeps every client, device and WO and asks the server only for what changed. **Every write sets `updatedAt`, and every delete also sets `tech/main.lastDeletionAt`**, in the same batch. The phone then reads the collections in full: at once if it was only following changes, or at the next opening if it was already following everything.
- A change writes only the fields that changed since the form was opened, so what another device changed meanwhile stays.
- Writes do not wait for the server. A refusal is told to the owner with one message, and only its error code is logged (RF-TECH-61).
- Search, duplicates and recommendations are pure Dart (`domain/clients`), over the copy on the phone.
- `security` is in `tech/main`, with a copy in the preferences of the phone: the lock must hold before there is a session or a connection. Signing out turns the copy off.

## Work orders

- `domain/workorders/WorkOrderRules` is pure Dart: what a change of state needs, what it does to the WO, the next step, the warranty, the "parada" and "pronta há n dias" warnings and the search. The reference results are in `tech-work-orders.json`.
- `IntakeActions` writes the client, the device, its unlock code and the WO in **one batch**.
- A change of state writes only its own fields, and the history grows with `arrayUnion` and shrinks (undo) with `arrayRemove`. Two devices keep both entries; the last one to reach the server is the state. When payments join, the WO needs versions like the Finance transactions.
- `domain/workorders/QuoteRules` is pure Dart too: issue, approve, put back and take back. Each returns the WO and the parts that change, and "Desfazer" writes both back.
- A quote is written whole (`quote`, `quoteInternal`, `previousQuote` and the amounts that came from it), so two devices never leave half of each. The last to reach the server stays.
- `QuoteActions` writes the WO and the price book in **one batch** when sending, and the WO and its parts in another when approving. If the quote or the state changed since the question was opened, nothing is written.
- `domain/parts/PartRules` (pure Dart) buys, corrects, cancels, receives, installs, and adds up the costs from the parts. `PartActions` writes the part, the WO, the bridge event and the price book in **one batch**. A purchase that Finance already handled is corrected in a server transaction, with its reversal. `BridgeRules` has one reversal logic for payments, purchases, lots and returns.
- `domain/claims/ClaimRules` (pure Dart) has the start of a claim, its steps, its costs and what is still open. `ClaimActions` writes the claim and its events in **one batch**, or in a server transaction when there is a reversal, and the replacement with its part or movement of stock. The claims (`tech/main/claims`) are kept on the phone like the WOs, for the list, "Hoje", the reminders and the profit. The reference results are in `tech-warranty.json`.
- `domain/stock/StockRules` (pure Dart) has the average cost, and `Stock` collects the movements of one change, so a change with several parts of the same item adds up. `domain/parts/ClosureRules` decides what happens to the parts of a cancelled WO, its returns and its reopening. The reference results are in `tech-stock.json` and `tech-cancelled-parts.json`.
- `StockWriter` puts the movements and the items in the **same batch** as the WO, its parts and its events. Movements are only created and their ids come from the part, so a batch sent twice is refused whole. The app then looks whether its movement is already on the server before saying that something failed.
- The stock is read when a screen needs it, never by the bench.

## Consumables, tools and profit

- `domain/overhead/OverheadRules` (pure Dart) has the totals, the search and the register of tools. `OverheadActions` writes the purchase and its event in one batch, or in a server transaction when there is a reversal. The reference results are in `tech-overhead.json`.
- `domain/profit/Profit` (pure Dart) works out a month or a year from the WOs and the purchases on the phone. **No totals are stored.** It uses the same cost of a WO as `PaymentRules`, so the two never disagree. The reference results are in `tech-profit.json`.
- Both screens read the purchases only when they open, and then only what changed.
- `workOrders/{wo}.openOrders.{partId}` is written one key at a time, like the payments: two phones that order different parts keep both.
- The parts of a WO are read when its page opens. Without a connection, a change that needs parts that are not on the phone is refused.
- `WorkOrderNumbering` watches the provisional WOs that the server already has and numbers them one at a time, oldest first, while the owner is signed in. It tries again on every change of the list and every 30 seconds ([flow](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-wo-numbering.md)).
- The fields of a client, a device, a recommendation and an unlock code are in `app/widgets`, shared by their own pages and by the intake.

## "Hoje" and notifications

- `domain/alerts/AlertRules` (pure Dart) says when each subject starts and which reminders to schedule. `domain/workorders/BenchFilter` has the lists of the bench and of "Atenção", so a count and the list it opens never disagree. The reference results are in `tech-dates-alerts.json`.
- `domain/home/MonthComparison` uses `Profit`, like the Lucro page. `domain/clients/ReferralStats` has the ranking and the sources (`tech-referrals.json`).
- `LocalAlertScheduler`, the order of the cards and their frame come from `castros_core`, shared with castros-finance. The app only gives its kinds and channels.
- `hideAmountsProvider` lives in memory and turns on again when the app is no longer in front, before Android takes the picture for the recent apps.
- Nothing new is read: everything comes from the WOs, clients and purchases already on the phone, plus one document (`system/settings`).

## TechWriter

Like the finance Ledger Writer, **one component builds every batch that touches money or counters**:

| Use case | Batch content |
|---|---|
| BuyPart / ReceivePart | `parts/{id}` (a purchase is written whole) · `workOrders/{wo}` costs, `openOrders.{id}` and status when the last part arrives · `priceBook` · `bridge/main/events/part-{id}` |
| ConsumeStock | `parts/{id}` (source stock, unit cost = avg) · `stockItems/{item}.quantityOnHand += −q` · `stockMovements/{part}-{n}` · WO costs. The same batch as the approval, when it comes from a quote |
| BuyLot / AnnulLot | `stockItems/{item}` · `stockMovements/{id}` · `bridge/main/events/stk-{id}`. Annulling is a transaction, only with a connection |
| ChangeStatus → closed, DecideParts | `workOrders/{wo}` (closure, `returnShipments.{n}`, costs) · `parts/{id}` · `stockItems` and `stockMovements` · `bridge/main/events/wo-{wo}-ret-{n}` |
| ReceiveRefund | `workOrders/{wo}.returnShipments.{n}` · `bridge/main/events/wo-{wo}-rfd-{n}` |
| ChangeClaim | `claims/{part}` · `bridge/main/events/part-{part}-ret`, `-rfd`, `-retrfd` |
| ReceiveReplacement | `claims/{part}.replacement` · `parts/{part}r` at cost 0, or `stockItems` and `stockMovements/claim-{part}-{n}` |
| RecordPayment | `workOrders/{wo}.payments.{id}` (only that key: another device may have added others) and its `payment` summary · `bridge/main/events/wo-{wo}-pay-{n}` |
| ChangeStatus → delivered | `workOrders/{wo}` (status, deliveredOn, warranty, history) · schedule items |
| RecordConsumableOrTool | `overheadExpenses/{id}` · `bridge/main/events/ovh-{id}` (never touches a WO) |
| IssueQuote / ApproveQuote | `workOrders/{wo}.quote` snapshot (client prices, labour, total) and `quoteInternal` · `priceBook` entries and observations · on approval: parts `planned` with `clientUnitCents` frozen · status change |
| Edit/annul after a confirmed bridge event | Original movement updated · reversal event `-rev-k` (+ new event) · `audit/` entry. In a **transaction**, only with a connection: without one it gives up within 10 s and nothing is written later. After a lost answer it is tried once more and counts once |
| Final number | The counter · `workOrders/{wo}.woNumber` · the number shown by its events still `pending` |

The rules of the bridge are in `domain/bridge` (which events a change writes) and `BridgeProducer` writes them. The status of the events of a WO is read only while its page is open. If it is `pending`, the event is overwritten; if `confirmed`/`dismissed`, it is reversed (RF-TECH-33). When the cache was behind, the rules refuse the whole batch and nothing changes.

## PublicSiteGateway (S2)

The only code that touches the site's Firebase project ([rules](04-domain/public-site.md)): reads and deletes `leads`, writes `reviewInvites` and `publicTracking`. `castros_core` opens the second Firebase app (`public`) and signs it in with the same Google credential, from the names `PUBLIC_FIREBASE_*` and `PUBLIC_SITE_URL` in `env/*.json`.

It runs **after** the TechWriter batch is committed and never inside it. The flag `publicTrackingPending`, written in that batch, is its queue. A failure is retried and never shown as an error of the WO.

## PricingEngine

A pure Dart function (TypeScript twin in the Hub), tested with `tech-pricing.json`:

```
quote(lines (+ priceRef per line), shipping, labour?, totalOverride?, settings)
  -> {lines (client prices), giftHost, partsClient, shippingClient, roundedTotal, adjustments, total, labour,
      comparison {cheapestShop, competitorTotal, ratio, status}, profit, warnings}
```

- Margin: degressive marginal brackets, minimum, optional cap, round-up step; per-line overrides (`percent`, `amount`, `price`).
- Gifts: client price 0, cost added to the host line's base.
- Totals: lines rounded up to the euro, total up to 5 €, then the competitor adjustment against the cheapest complete reference shop: target from degressive marginal brackets on the shop's total (85/80/75/70%), ceiling = target + 10%; +5 € steps up to the target (never above the ceiling), one −5 € step above the ceiling (never leaving less than the profit floor).
- `PriceBookRules` (domain) makes the `partKey`; the quote window takes the shop prices from the copy of the book on the phone, and the book is updated in the same batch as the quote. It is merged with `set(merge: true)`: with `mergeFields`, `arrayUnion` starts again from an empty list.
- Cancellation is not here: `PaymentRules.cost` adds up the loss and `ClosureRules` has the destinations of the parts.
- The **client view** and the **internal view** are produced from two separate projections of the result. The client projection (`WoDocumentBuilder`, WhatsApp text) never receives cost or margin fields.

## QR import

- `mobile_scanner` streams barcodes. The scanner screen buffers CT1 parts by `sessionId` for 10 minutes.
- `Ct1Codec` and `PayloadValidator` are **pure Dart** and run the shared vectors (`qr-codec.json`) plus fuzz tests (random bytes, truncated parts, wrong CRC, oversized inflate).
- `CatalogCache` keeps every published version it has seen (`testCatalog/published/versions/*` via Firestore cache). Missing versions are fetched on demand.

## Photos and files

- `application/files/OrderFiles` does everything with the files of a WO, one change at a time, because each one counts the photos: add, change the kind, delete, make a PDF, discard, release what waited for the final number.
- A photo is written in Firestore first (`photos/{id}` without `file`, and `photoCount`), and then goes to the queue of `castros_core`. `FileTarget` writes the reference when it is in the Drive.
- On the phone: a thumbnail of 320 px that stays, the photo while it waits in the queue, and photos and PDFs opened again as copies that Android may delete. Signing out deletes them all.
- `app/PhotoPicker` opens the camera of the phone (`image_picker`) again and again. It notes the WO and the kind before it opens, so a photo is not lost when Android closes the app (`_recoverPhotos` in `app.dart`).
- Lists of photos and documents are read only while the page of their WO is open.
- Deleting a WO needs a connection. The files go to the trash after the page closes.
- `application/files/Invoices` does the same for the invoices of the suppliers (`tech/main/invoices`), and both share `DriveFiles`: one change at a time, open or download, trash, and what waits for the number. The PDF of paper is made by `castros_core` (`pdfOfPhotos`).
- An invoice of a form that was not saved yet is only a copy on the phone, which leaving the form deletes. `app/widgets/invoices.dart` has the one field and the one list that the three kinds of purchase use. Invoices are read only while the page of their purchase is open.
- `application/files/ClaimFiles` does the same for the videos and the proof of shipment of a claim. `copyVideo` of `castros_core` makes the copy without the place, and the queue sends it in pieces, on Wi-Fi unless this phone says otherwise. A video of a form that was not saved is deleted when leaving it.
- Files are chosen with `file_selector`. What a file is comes from its content, not from its name.

## PDF

- `package:pdf` draws both documents (`data/pdf`), in another isolate. Fonts: Inter TTF bundled (`assets/fonts/`, with its licence), logo as a bundled asset `logo-v1`. Seeing and sharing the file go through `castros_core` (`viewFile`, `shareFile`).
- `domain/files/DocumentRules` produces the contract model, its hash, the versions and the file names (`tech-documents.json`). It is checked against `wo-document.schema.json` before it is drawn.
- Golden tests render `contracts/examples/wo-document.*.example.json` and compare with reference PNGs (the Hub does the same with `@react-pdf`).

## Source layout (differences from the template)

```
lib/
├── domain/
│   ├── clients/ · devices/   # search, duplicates, recommendations, unlock pattern
│   ├── workorders/        # state machine, numbering, warranty
│   ├── pricing/           # PricingEngine (margins, gifts, totals, competitor step)
│   ├── parts/ · suppliers/   # orders, arrival, supplier warranty, costs, parts of a cancelled WO
│   ├── claims/            # claims to the suppliers
│   ├── payments/          # what was paid and is due, profit, funding sources
│   ├── bridge/            # events for castros-finance
│   ├── stock/             # weighted average
│   ├── diagnostics/       # Ct1Codec, PayloadValidator, Comparison
│   ├── files/             # photos (limit, names), PDFs (model, versions), invoices (folder, parts bought together)
│   └── alerts/
├── application/           # use cases and repository interfaces: no Firestore, no screens
├── data/
│   ├── firestore/         # TechStore and the repositories
│   │                      # with StockWriter and BridgeProducer
│   ├── tech_writer.dart
│   └── catalog_cache.dart
└── features/
    ├── files/             # what was not sent to the Drive
    ├── bench/ · intake/ · workorders/ · quote/ · price_book/ · clients/ · devices/ · suppliers/ · claims/ · stock/ · consumables_tools/
    ├── scanner/ · pairing/ · checklist/
    └── home/ · referrals/ · profit/ · settings/ · onboarding/
```

Boundary lint (`import_lint` in `analysis_options.yaml`, checked by `dart run tool/check_boundaries.dart`): no imports from any `finance` package or folder. Bridge events are built only from `contracts/bridge_event.dart`.

`check_boundaries.dart` compares every pair of folders in `features/`, so a new feature needs no rule of its own.

## Permissions (Android)

| Permission | Why | When requested |
|---|---|---|
| `CAMERA` | QR scanning (R3) | First scan. Photos and videos use the camera app of the phone and need no permission |
| `POST_NOTIFICATIONS` | Alerts | Once, the first time there is something to remind; later in Definições → Avisos |
| `RECEIVE_BOOT_COMPLETED` | Schedules the alerts again after a restart | — |
| (none for storage) | Photos via `image_picker`, files via `file_selector`, and the app's own cache | — |
