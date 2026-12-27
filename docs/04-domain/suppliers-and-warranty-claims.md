# Suppliers, part orders and supplier warranty claims (RMA)

> Requirements: RF-TECH-16, 18, 79, 81…86 · Gherkin: ENC-01…12, GAR-03…09 · Vectors: `tech-part-orders.json`, `tech-warranty.json`, `tech-dates-alerts.json` (`partAlerts`). Fixtures use generic names ("Fornecedor A") and "correio registado" for the carrier.

## Suppliers

Managed in the Tech app (Mais → **Fornecedores**), with a quick add while ordering (name and warranty). The Hub gets the same page with its Tech module. Names are unique, without counting capitals, accents and spaces.

| Field | Notes |
|---|---|
| `name`, `website`, `contact`, `notes` | Free text |
| `warranty` | Default warranty for parts from this supplier: `{unit: days \| months, value}` or none. Some suppliers give more time than others |
| `returnShippingRefundCapCents` | How much of the return shipping the supplier usually refunds when a fault is confirmed (empty = no known limit) |
| `defaultCarrier` | e.g. "Correio registado" |
| `active` | "Arquivar" hides a supplier from the pickers; "Repor" brings it back. The parts keep the name they were bought with |

The list shows the warranty. The number of parts bought, the open claims and the claim success rate (confirmed / closed claims) come with the claims.

## Part order tracking

Every part bought for a WO has its own state. The WO moves on its own when the last pending part arrives.

```mermaid
stateDiagram-v2
  direction LR
  [*] --> planned: quote approved (Pendente de compra)
  planned --> ordered: Encomendar (supplier, order ref, tracking?, expected date?)
  ordered --> received: Rececionar (receivedOn) · supplier warranty starts
  received --> installed: WO Pronta or delivered (automatic)
  ordered --> planned: Anular encomenda
  received --> ordered: Afinal não chegou
  [*] --> received: taken from stock
  installed --> [*]
```

| State | PT-PT | Data recorded |
|---|---|---|
| `planned` | Pendente de compra | From the approved quote (client price frozen) |
| `ordered` | Encomendada | `orderedOn`, supplier, order reference, tracking number (optional, carrier link when known), `expectedOn` (optional), cost and shipping |
| `received` | Rececionada | `receivedOn`: **start of the supplier warranty** |
| `installed` | Instalada | `installedOn`: the day the WO became Pronta or was delivered. "Não foi instalada" puts one back |

**WO status follows the parts** (vector `woStatusFromParts`):

```mermaid
flowchart LR
  A["WO Aguarda Aprovação"] -->|approved| B{"Any part<br/>pendente de compra<br/>or encomendada?"}
  B -- yes --> C["WO Aguarda Peças"]
  B -- no --> D["WO Aguarda Reparação"]
  C -->|last part rececionada| D
  D -->|owner starts| E["WO Em Reparação"]
```

- The automatic move is written to the status history ("Todas as peças rececionadas").
- A dropped part does not hold the WO. An extra one does while the WO is in Aguarda Peças, but adding it never moves the WO back.
- If two phones without a connection each receive one of the last two parts, neither sees the other. The WO stays in Aguarda Peças and its page offers "Passar a Aguarda Reparação".
- **Late order (`partOrderLate`)**: `today > expectedOn`, or, without an expected date, `partLateDays` (14) after `orderedOn`. The WO keeps `openOrders` (what is on its way, by part), so the bench shows "encomenda atrasada" without reading the parts. Notification and days: [dashboards-alerts](dashboards-alerts.md#notifications).

## Buying

One form for one or more parts: supplier (required), warranty (from the supplier, editable), real cost of each part, shipping, where the money came from, date, and optional order reference, tracking and expected date.

| Case | What happens |
|---|---|
| "Já a tenho comigo" | The part is received on the day it was bought |
| "Já estava paga: não avisar" | Counts as a cost, without a bridge event |
| Shipping | Goes to the first part of the purchase, and to its event |
| Bridge | One event per part, `part-{partId}`, when it is **bought**, because that is when the money leaves |
| Corrected or cancelled, event `pending` | The same event is rewritten, or becomes `dismissed`. Works offline |
| Corrected or cancelled, event `confirmed` | Reversal `part-{partId}-rev-1` and, if there is still a purchase, `part-{partId}n2`. Needs a connection |
| Finance confirmed while the phone was offline | The rules refuse everything that was written together, and the app tells the owner |
| Cancelled before it arrived | The part goes back to Pendente de compra, with the cost of the quote |
| Cancelled after it arrived | The part stays, with the cost of the quote and without a purchase |
| Two phones buy the same part | A purchase is written whole, so the last one to arrive stays, never half of each |
| Tracking | "Copiar tracking" or, when it is a link, "Seguir encomenda" |
| WO with purchases | Cannot be deleted while it is in Receção |

The [price book](price-references.md) learns the real cost of each purchase. Supplier, costs and tracking are never in the quote, in the text for the client or in the logs.

**New quote with a part already bought.** If the part is still in the quote, it keeps its order and its real cost, and its quantity cannot change (another line can be added). If it was left out, it becomes `isDropped`: a cost that is not charged and does not hold the WO.

## Supplier warranty

```
until = receivedOn + supplier warranty     (days, or calendar months clamped to the month end)
```

The term comes from the supplier and can be changed on the part. The warranty only exists once the part is received.

| Vector case | Received | Term | Until | Claim on | Result |
|---|---|---|---|---|---|
| Fornecedor A | 10/01/2026 | 12 months | 10/01/2027 | 01/12/2026 | **Em garantia** |
| Fornecedor B (ordered 20/10, received 31/10) | 31/10/2025 | 90 days | 29/01/2026 | 29/01/2026 | **Em garantia** (counts from reception) |
| Fornecedor B | 31/10/2025 | 90 days | 29/01/2026 | 20/02/2026 | **Exceção possível** (expired 22 days ago) |
| Fornecedor B | 31/10/2025 | 90 days | 29/01/2026 | 05/03/2026 | **Expirada há 35 dias**: claim allowed as an exception request, warning "recusa provável" |
| Fornecedor C | 29/02/2024 | 24 months | 28/02/2026 | 28/02/2026 | **Em garantia** (month end) |
| Ordered, not received | — | — | — | — | Warranty not started |
| Fornecedor D | — | none | — | — | No warranty |

## Claims (RMA)

**A claim is never blocked by dates**: the supplier may still open an exception (for example after a batch of defective parts), and nobody knows without asking. The app only adapts the starting point and the warning:

| Warranty on the claim date | Starts as | Warning |
|---|---|---|
| In warranty | RMA aberto | — |
| Expired 1–30 days ago | Pedido de exceção | "Garantia expirada há N dias" |
| Expired more than 30 days ago | Pedido de exceção | "Garantia expirada há N dias · recusa provável" |
| Part not received yet / supplier without warranty | Pedido de exceção | "Sem garantia registada" |

A claim is opened from a part, usually from a WO in **Em Garantia**, but also for a part that arrives defective. The **anomaly video sent to the supplier is mandatory** to save it.

```mermaid
stateDiagram-v2
  [*] --> exceptionRequested: expired → Pedir exceção (never blocked)
  [*] --> rmaOpen: in warranty → Abrir RMA (RMA nº, date)
  exceptionRequested --> rmaOpen: Exceção aceite
  exceptionRequested --> exceptionRefused: Exceção recusada
  rmaOpen --> shipped: Enviada (carrier, tracking, shipping cost)
  shipped --> confirmedReplacement: Avaria confirmada · substituição
  shipped --> confirmedRefund: Avaria confirmada · reembolso
  shipped --> rejected: Avaria não confirmada
  confirmedReplacement --> [*]: ask "O fornecedor reembolsa os portes?"
  confirmedRefund --> [*]: ask "O fornecedor reembolsa os portes?"
  rejected --> [*]
  exceptionRefused --> [*]
```

| Step | Data |
|---|---|
| Open | Anomaly description (≤ 500), **video** (required), for an exception: date requested and the supplier's answer |
| RMA | RMA number, opened on, supplier instructions (notes) |
| Shipping | Shipped on, carrier (default "Correio registado"), **tracking number** (opens the carrier's tracking page when a URL template is configured), return shipping cost, proof of shipment photo (optional) |
| Result | Resolved on; replacement (new part line at cost 0 linked with `replacesPartId`, state `ordered` → `received`, its own warranty from its reception) or refund amount |
| Shipping refund | Only after a **confirmed** fault: "O fornecedor reembolsa os portes?" Sim → amount, proposed as min(return shipping, supplier limit) and capped by it; Não → recorded |

### Money and profit

| Movement | Bridge event | Warranty cost |
|---|---|---|
| Return shipping paid | `part-{partId}-ret` · out | + amount, on `shippedOn` |
| Part refunded | `part-{partId}-rfd` · in | − amount, on the refund date |
| Return shipping refunded | `part-{partId}-retrfd` · in | − amount, on the refund date |

| Vector claim | Calculation | Net warranty cost |
|---|---|---|
| Fornecedor A, confirmed, replacement, shipping 4,50 € refunded (limit 5,00 €) | 4,50 − 4,50 | **0,00 €** |
| Fornecedor B, confirmed, refund 38,50 €, shipping 4,50 € but limit 3,00 € | 4,50 − 38,50 − 3,00 | **−37,00 €** (recovered) |
| Not confirmed | 4,50 | **4,50 €** (no refund question) |
| Exception refused | — | **0,00 €** (nothing shipped) |
| Exception accepted, replacement, supplier does not refund shipping | 3,90 | **3,90 €** |

Warranty costs count in the monthly profit on their dates, in the line "Garantias", like the rework costs of a WO in Em Garantia.

### Alerts and dashboard

- **Reclamações ao fornecedor por resolver**: claims in `exceptionRequested`, `rmaOpen` or `shipped`, oldest first, with the days since the last step.
- `claimStalled` alert: no step for 14 days (`claimStalledDays`).
