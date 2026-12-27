# Documentation — castro's tech

| # | Document | Language | Content |
|---|---|---|---|
| 01 | [Requirements](01-requirements.md) | PT | 33 user stories (`US-TECH`), 97 functional requirements (`RF-TECH`) |
| 02 | [Gherkin](02-gherkin.md) | PT | Quote with margins, gifts and competitor comparison · parts of a cancelled WO · QR report import · unlock code · part orders · warranties and RMA · referrals · consumables and tools · monthly profit · public site |
| 03 | [Traceability](03-traceability.md) | PT | `US → RF → test case` |
| 04 | [Domain rules](04-domain/) | EN | [WO lifecycle](04-domain/wo-lifecycle.md) · [Quote, margins, payments & profit](04-domain/pricing-payments-profit.md) · [Price book & reference shops](04-domain/price-references.md) · [Device unlock code](04-domain/device-passcode.md) · [Parts & stock](04-domain/parts-and-stock.md) · [Suppliers, orders & warranty claims](04-domain/suppliers-and-warranty-claims.md) · [Consumables & tools](04-domain/consumables-and-tools.md) · [Clients, devices & GDPR](04-domain/clients-devices-gdpr.md) · [Diagnostics](04-domain/diagnostics.md) · [Documents (PDF)](04-domain/documents-pdf.md) · [Dashboards & alerts](04-domain/dashboards-alerts.md) · [Public site](04-domain/public-site.md) |
| 05 | [App architecture](05-architecture.md) | EN | Flutter components, Tech writer, QR, PDF, offline |
| 06 | [Screens](06-screens.md) | EN | App and Hub Tech module |
| 07 | [Seed data](07-seed-data.md) | EN | Labels, defaults, intake conditions |

## Related documents in castros-hub

| Topic | Link |
|---|---|
| Firestore schema `tech/**` | [firestore-schema.md](https://github.com/castros-labs/castros-hub/blob/main/docs/03-data/firestore-schema.md) |
| WO numbering flow | [seq-wo-numbering.md](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-wo-numbering.md) |
| QR import flow + decoding activity | [seq-diagnostic-qr.md](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-diagnostic-qr.md) |
| Bridge (producer side) | [seq-bridge.md](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-bridge.md) |
| Requests, tracking and reviews of the public site | [seq-lead-to-wo.md](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-lead-to-wo.md) |
| Drive uploads + queue | [seq-drive-upload.md](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-drive-upload.md) |
| Contracts (QR, catalog, bridge event, WO document) | [contracts/](https://github.com/castros-labs/castros-hub/tree/main/contracts) |

## Shared test vectors (`castros-hub/contracts/test-vectors/`)

| File | Rule |
|---|---|
| `tech-pricing.json` | Degressive margin, manual margins, gifts, whole-euro lines, 5 € totals with the competitor adjustment (target by degressive brackets on the shop's price, −5 € above the ceiling), typed totals, payment status, cancelled-WO losses |
| `tech-profit.json` | Monthly P&L by delivery date, cancelled-WO losses, parts kept in inventory, warranty rework, consumables & tools, average profit per WO, year |
| `tech-overhead.json` | Consumables and tools: totals of a period, bridge events of a purchase, its corrections and reversals, register of tools |
| `tech-stock.json` | Weighted average cost and consumption; units already expensed by a cancelled WO |
| `tech-comparison.json` | Pre/post diagnostic comparison classes |
| `tech-dates-alerts.json` | Repair warranty dates; stalled / ready / unpaid / deposit alerts; late part orders |
| `tech-referrals.json` | Referral ranking (clients, delivered WOs, revenue, profit), source share, re-attribution |
| `tech-warranty.json` | Supplier warranty from reception, claim eligibility (in warranty, exception window, expired), RMA money (return shipping, refunds, shipping refund cap), WO status from parts |
| `public-tracking.json` | Id of the public tracking document (shared with the site and the Hub) |
| `qr-codec.json` | CT1 decoding (shared with Castro's Test) |

The figures in these docs come from the reference implementation that produced the vectors.

## Future ideas

Not scheduled (no deadlines). To explore later, within the 0 € constraint:

| Idea | Notes |
|---|---|
| **AI agent for repairs** | Open WOs and check order/WO status by chatting with an agent (e.g. "abre uma WO para o portátil do cliente A, ecrã partido" or "em que estado está a WO-0042?"). Needs a careful choice of channel and model so that it stays at 0 € and never exposes client data to third parties. Candidates: an in-app chat that calls the same use cases (create WO, change status) with confirmation before any write |
| Quote PDF | Optional PDF version of the quote (today: WhatsApp text with client prices only) |
| Reference prices from a link or screenshot | An AI agent could read a shop page or screenshot shared by the owner and propose the service price for the price book (always confirmed by the owner; no scraping) |
