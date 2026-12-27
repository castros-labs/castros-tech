# Suppliers, part orders and supplier warranty claims (RMA)

> Requirements: RF-TECH-16, 18, 79…86 · Gherkin: ENC-01…12, GAR-03…10, GAR-14…21 · Vectors: `tech-part-orders.json`, `tech-warranty.json`, `tech-dates-alerts.json` (`partAlerts`, `claimReminders`), `tech-profit.json`. Fixtures use generic names ("Fornecedor A") and "correio registado" for the carrier.

## Suppliers

Managed in the Tech app (Mais → **Fornecedores**), with a quick add while ordering (name and warranty). The Hub gets the same page with its Tech module. Names are unique, without counting capitals, accents and spaces.

| Field | Notes |
|---|---|
| `name`, `website`, `contact`, `notes` | Free text |
| `warranty` | Default warranty for parts from this supplier: `{unit: days \| months, value}` or none. Some suppliers give more time than others |
| `returnShippingRefundCapCents` | How much of the return shipping the supplier usually refunds when a fault is confirmed (empty = no known limit) |
| `defaultCarrier` | e.g. "Correio registado" |
| `active` | "Arquivar" hides a supplier from the pickers; "Repor" brings it back. The parts keep the name they were bought with |

The list shows the warranty, the open claims and how many were accepted (confirmed / answered). The number of parts bought is only in the Hub: on the phone it would read the parts of every WO.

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
| Expired 1–30 days ago | Exceção pedida | "Garantia expirada há N dias" |
| Expired more than 30 days ago | Exceção pedida | "Garantia expirada há N dias: recusa provável" |
| Part not received yet / supplier without warranty | Exceção pedida | "Sem garantia registada" |

A claim is opened from the menu of a part ("Reclamar ao fornecedor"), usually in a WO in **Em Garantia**, but also for a part that arrives defective or of a cancelled WO. The **anomaly video sent to the supplier is mandatory** to save it. One claim per line of parts.

**A part from the stock** can be claimed too. Nobody knows which lot it came from, so the owner chooses the supplier and, if known, the day it was bought. Without that day there is no warranty to count, and the claim starts as an exception request.

```mermaid
stateDiagram-v2
  state result <<choice>>
  [*] --> exceptionRequested: expired or without warranty (never blocked)
  [*] --> rmaOpen: in warranty
  exceptionRequested --> rmaOpen: Exceção aceite
  exceptionRequested --> exceptionRefused: Exceção recusada
  rmaOpen --> shipped: Peça enviada (carrier, tracking, shipping cost)
  rmaOpen --> result: some suppliers decide with the video alone
  shipped --> result
  result --> confirmedReplacement: Avaria confirmada · substituição
  result --> confirmedRefund: Avaria confirmada · reembolso
  result --> rejected: Avaria não confirmada
  confirmedReplacement --> [*]: the part arrived, shipping answered
  confirmedRefund --> [*]: the money arrived, shipping answered
  rejected --> [*]
  exceptionRefused --> [*]
```

| Step | Data |
|---|---|
| Open | Anomaly description (≤ 500) and **video** (required). For an exception, the supplier's answer and its day |
| RMA | RMA number, opened on, supplier instructions (notes) |
| Shipping | Shipped on, carrier (default "Correio registado"), **tracking number** or link, return shipping cost and where the money came from, proof of shipment photo (optional) |
| Result | Resolved on, and the amount that the supplier promised, for a refund. It can be recorded without a shipment |
| Received | "Recebido" for a refund, with the real amount and the day, or "Não vai haver reembolso". "Peça chegou" for a replacement ([below](#replacement)) |
| Shipping refund | Only after a **confirmed** fault, and when shipping was paid: "O fornecedor reembolsa os portes?" Sim → amount, proposed as min(return shipping, supplier limit) and capped by it; Não → recorded |

**Going back.** "Voltar um passo atrás" undoes the last step, and the shipment and the amounts can be corrected. A replacement that arrived has to be taken back first. A claim can be deleted only without money or a replacement; its videos go to the trash of the Drive (30 days).

**While a part has a claim** its purchase cannot be annulled, and it cannot go back to the stock or to the supplier by another way: the claim is deleted first. On a cancelled WO it is not in the question about the destination of the parts.

### Videos

| Topic | Rule |
|---|---|
| Where from | The camera of the phone or its gallery. The app does not compress them |
| Limit | 200 MB each, 5 per WO, over all its claims. They do not count for the 20 photos and are never in the PDFs |
| Privacy | The app keeps a copy of the picture and the sound, **without the place, the date or the phone** of the recording. A video that it cannot copy like that is refused, with the reason |
| Folder and name | `Tech/WO/{woNumber}/{woNumber}_avaria_{date}_{time}_{id}.mp4`; proof of shipment `…_envio_….jpg`. With a provisional number they wait for the final one |
| Sending | In the background, in pieces, going on from where they stopped, and by default only on Wi-Fi: "À espera de Wi-Fi". Each phone has its own choice in Definições ([flow](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-drive-upload.md#videos-warranty-claims-of-castros-tech)) |
| Before it is sent | It can already be seen and shared with the supplier, from the phone that has it |

### Replacement

When it arrives, the owner chooses where it goes. The app proposes the stock when the WO was already delivered.

| Choice | What happens |
|---|---|
| **Usar nesta reparação** | A new part in the WO, `{partId}r`, **at cost 0** because the faulty one was already counted, with `replacesPartId` and its own warranty from that day. It can have a claim of its own |
| **Guardar no stock** | Enters the stock as units already counted (`expensedUnits`), like a part of a cancelled WO, so the next WO that uses it counts 0 and the average cost stays. The stock does not keep warranties |

It never changes the state of the WO nor what the client pays. "Afinal não chegou" takes it back, unless it was already used in another repair.

### Money and profit

| Movement | Bridge event | Warranty cost |
|---|---|---|
| Return shipping paid | `part-{partId}-ret` · out | + amount, on `shippedOn` |
| Part refunded | `part-{partId}-rfd` · in | − amount, on the day it was **received** |
| Return shipping refunded | `part-{partId}-retrfd` · in | − amount, on the day it was **received** |

Finance is only told when the money moves. A promised refund counts nowhere until "Recebido". A correction follows the rules of the purchases ([Buying](#buying)): a pending event is rewritten or dismissed, and a confirmed one gets the reversal `part-{partId}-ret-rev-1` and then `part-{partId}n2-ret`.

| Vector claim | Calculation | Net warranty cost |
|---|---|---|
| Fornecedor A, confirmed, replacement, shipping 4,50 € refunded (limit 5,00 €) | 4,50 − 4,50 | **0,00 €** |
| Fornecedor B, confirmed, refund 38,50 €, shipping 4,50 € but limit 3,00 € | 4,50 − 38,50 − 3,00 | **−37,00 €** (recovered) |
| Not confirmed | 4,50 | **4,50 €** (no refund question) |
| Exception refused | — | **0,00 €** (nothing shipped) |
| Exception accepted, replacement, supplier does not refund shipping | 3,90 | **3,90 €** |

Warranty costs count in the monthly profit on their dates, in the line "Garantias", like the rework costs of a WO in Em Garantia. They are not in the profit of the WO.

### Alerts and dashboard

- **Por resolver**: claims in `exceptionRequested`, `rmaOpen` or `shipped`, and confirmed ones that still wait for the part, the money or the answer about the shipping. Mais → Reclamações has them first, with the days since the last step.
- `claimStalled` alert: one of those without a step for 14 days (`claimStalledDays`), and every 7 days after that.

### Where it is kept

A claim is a document of its own, `tech/main/claims/{partId}`, with its videos and proof inside, and not a field of the part. The list, the alerts and the profit read one collection without opening every WO, and older versions of the app go on reading the parts. Everything works without a connection, except correcting an amount that Finance already confirmed. The ids of the events, of the new part and of the movement of stock come from the claim, so what two phones do twice counts once: the rules refuse the second one and the app tells the owner.
