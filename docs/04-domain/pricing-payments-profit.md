# Quote, part margins, competitor comparison, payments and profit

> Requirements: RF-TECH-12, 13, 16, 24…29, 62…66, 68…70 · Gherkin: ORC-01…26, CAN-01…06 · Vectors: `tech-pricing.json`, `tech-profit.json`. All figures below come from the reference implementation that produced those vectors.

## Principles

1. **The quote is built from the base cost of each part.** The app adds an **internal margin** per part to get the client price.
2. **No cents for the client.** Part prices, shipping charged and labour shown to the client are **whole euros**, and every quote total is a **multiple of 5 €**. This makes cash and MB Way payments simple.
3. **A WO only has parts and labour.** Shipping is passed on, rounded up to the euro, on its own line. Consumables and tools are managed in their own tab and never touch a WO ([consumables-and-tools.md](consumables-and-tools.md)).
4. **Labour starts at 20,00 €** and can be changed per WO. It also absorbs the rounding to 5 € and the competitor adjustment, so it is the only line that moves (on a quote far below the shops it can grow well above 20 €).
5. **Stay below the reference shops.** Their prices already include labour, so the app compares the **final total** of the quote with what they would charge for the same repairs ([price-references.md](price-references.md)).
6. **Quotes are free.** There is never a diagnostic fee.
7. **Costs and margins are internal.** They show only in the owner's views (Tech app and Hub), never in PDFs, WhatsApp texts or anything the client sees. The PDF model (`wo-document.schema.json`) has no field for them.

## Margin algorithm: degressive marginal brackets

A flat 10% is unfair at both ends: on a 5 € part it earns 0,50 €, and on a 250 € part it adds 25 €, which can push the price close to reputable shops and get the quote refused. The default is therefore a **degressive marginal** rate, like income-tax brackets. Each slice of the cost has its own rate:

| Slice of the part's cost | Rate on that slice |
|---|---|
| 0 → 50 € | **10%** |
| 50 → 150 € | **6%** |
| above 150 € | **3%** |

```
margin = Σ (slice of cost × slice rate)       rounded to the cent (half-even)
margin = max(margin, 1,00 €)                  minimum margin
margin = min(margin, cap)                     optional cap (off by default)
client unit price = round UP (cost + margin) to the next whole euro
```

Why this rule is the fairest of the options considered:

- **The absolute margin always grows with the cost** (a dearer part never earns less), while the **percentage falls**, so expensive parts stay competitive.
- **It is continuous.** Because the rates apply to slices, crossing 50 € or 150 € never makes the price jump. The reference implementation checks every cost from 0 to 600 € and confirms that a dearer part never gets a lower price.
- **The 1 € minimum** keeps very cheap parts worth the effort. **Rounding up to the euro** removes cents and never lowers the margin.
- Brackets, rates, minimum, cap and rounding steps are **settings** (`tech/main.pricing`), so they can follow the market.

| Part cost | Margin | Client price | Effective margin |
|---|---|---|---|
| 5,00 € | 1,00 € (minimum) | 6,00 € | 20% |
| 12,40 € | 1,60 € (1,24 € + rounding) | 14,00 € | 12,9% |
| 38,50 € | 4,50 € (3,85 € + rounding) | 43,00 € | 11,7% |
| 50,00 € | 5,00 € | 55,00 € | 10% |
| 50,01 € | 5,99 € | 56,00 € | 12% (no jump: +1 € only from rounding) |
| 100,00 € | 8,00 € (5 + 3) | 108,00 € | **8%** |
| 250,00 € | 14,00 € (5 + 6 + 3) | 264,00 € | **5,6%** (a flat 10% would give 275,00 €) |

### Manual adjustment per part

Each quote line can override the automatic margin:

| Mode | Example | Result |
|---|---|---|
| `auto` (default) | 38,50 € | 43,00 € |
| `percent` | aftermarket screen 20,00 € at **150%** | **50,00 €** |
| `amount` | 80,00 € + 15,00 € | 95,00 € |
| `price` (exact client price, whole euros) | cost 60,00 €, price 80,00 € | 80,00 € (margin 20,00 €) |

**Margin profiles** (settings) save reusable rules, for example "Ecrã aftermarket: 150%" or "Bateria: auto". The price book remembers the last profile used for each part and proposes it next time.

## Gifts ("oferta")

A quote line can be ticked **"Oferta"**. The client sees it as "Oferta · 0 €", and **its cost is added to the cost base of a host line**: by default the dearest real part (e.g. the screen), or another line the owner picks. The host's margin rule is then applied to the combined cost.

| Quote | Lines (cost) | Client lines | Total | Internal profit |
|---|---|---|---|---|
| Screen + gift film | Ecrã 38,50 € · Película 2,50 € (oferta) | Ecrã **46 €** (base 41,00 €) · Película **Oferta** | 70 € | 29,00 € |
| No host part available | Película 2,50 € (oferta) | Película Oferta | 20 € | 17,50 € (real gift: cost reduces profit, warning "Lucro abaixo de 20 €") |

Gift lines are excluded from the competitor comparison: a reference shop would not charge for them either.

## Totals: multiples of 5 € and the competitor adjustment

```
shipping charged = round UP (shipping cost) to the euro
T0               = round UP (Σ client lines + shipping charged + labour) to a multiple of 5 €
reference        = cheapest reference shop that has a price for every comparable line
                   (sum of its service prices × quantity; labour already included)
target           = Σ (slice of the reference × slice rate)      degressive marginal brackets
ceiling          = target + 10% of the reference

if T0 < target:            repeat T = T + 5 until T ≥ target, never going above the ceiling
if target ≤ T0 ≤ ceiling:  T = T0
if T0 > ceiling:           T = T0 − 5 once, only if the WO profit stays ≥ 20 €  (otherwise T = T0)
if no reference:           T = T0
labour shown to client = T − Σ client lines − shipping charged
```

### Target brackets: the dearer the repair, the lower the percentage

The target works like the part margin: each slice of the reference shop's price has its own rate. The client of an expensive repair saves a bigger share, and because the rates apply to slices, a dearer repair never gets a lower target in euros (checked for every reference from 0 to 1 000 €).

| Slice of the reference shop's total | Target rate on that slice |
|---|---|
| 0 → 50 € | **85%** |
| 50 → 150 € | **80%** |
| 150 → 300 € | **75%** |
| above 300 € | **70%** |

| Reference shop total | Target | Effective % | Ceiling (target + 10%) |
|---|---|---|---|
| 30,00 € | 25,50 € | 85% | 28,50 € |
| 79,90 € | 66,42 € | 83,1% | 74,41 € |
| 100,00 € | 82,50 € | 82,5% | 92,50 € |
| 150,00 € | 122,50 € | 81,7% | 137,50 € |
| 178,99 € | 144,24 € | 80,6% | 162,14 € |
| 300,00 € | 235,00 € | 78,3% | 265,00 € |
| 500,00 € | 375,00 € | **75%** | 425,00 € |

- **Far below the shop, climb to the target.** The app adds 5 € at a time until the total reaches the target. The client still saves enough to make the choice obvious (new clients), and the owner does not give away the whole difference. The last step may land a little above the target, but never above the ceiling.
- **Between target and ceiling, nothing changes.**
- **Above the ceiling, one step down.** A single −5 € step, so the price never drops far below the cost-based value.
- **The 20 € profit floor** (per WO) stops a −5 € step when it would leave the WO earning less than 20 € (`minProfitCents`, configurable). When it does, the alert explains why the price could not come down.
- **Comparable lines** are the parts that correspond to a repair a shop sells (screen, battery, charging port). Accessory parts that the shop's service already includes (adhesive, screws) are marked **not comparable** in the price book and left out.
- Brackets and the ceiling gap are settings (`competitorBrackets`, `competitorCeilingGapBp`).
- **Status** shown in the quote window and on the WO:

| Status | Condition | Display |
|---|---|---|
| `competitive` | total ≤ ceiling | 🟢 "x% da Loja B" |
| `close` | between the ceiling and 100% | 🟡 "x% da Loja B" |
| `aboveCompetitor` | total > reference | 🔴 alert **"Preço acima da concorrência"** with both shop totals |
| `incomplete` | no shop has a price for every comparable line | ⚪ "Sem referência completa": asks for the missing prices |

| Vector quote | Client lines | Shipping | Reference → target / ceiling | T0 | Step | **Total** | Labour shown | Profit | Status |
|---|---|---|---|---|---|---|---|---|---|
| Screen + gift film | 46 € | 0 | Loja B 79,90 € → 66,42 / 74,41 € | 70 € | between → keep | **70 €** | 24 € | 29,00 € | 🟢 87,6% |
| Battery + adhesive (not comparable) + shipping 6,17 € | 27 € + 3 € | 7 € | Loja B 79,00 € → 65,70 / 73,60 € | 60 € | **+5 × 2** | **70 €** | 33 € | 38,67 € | 🟢 88,6% |
| Screen costing 100 € | 108 € | 0 | Loja A 139,00 € → 113,70 / 127,60 € | 130 € | **−5** (profit 25 € ≥ 20 €) | **125 €** | 17 € | 25,00 € | 🟢 89,9% |
| Charging port costing 7 € | 8 € | 0 | Loja B 29,99 € → 25,49 / 28,49 € | 30 € | −5 would leave 18 € profit → keep | **30 €** | 22 € | 23,00 € | 🔴 above |
| Speaker costing 5 € | 6 € | 0 | Loja B 38,00 € → 32,30 / 36,10 € | 30 € | **+5** | **35 €** | 29 € | 30,00 € | 🟢 92,1% |
| Volume button costing 3 € | 4 € | 0 | Loja B 30,00 € → 25,50 / 28,50 € | 25 € | 30 € would pass the ceiling → stop | **25 €** | 21 € | 22,00 € | 🟢 83,3% |
| Screen + battery (two repairs) | 43 € + 27 € | 0 | Loja A 178,99 € (only shop with both) → 144,24 / 162,14 € | 90 € | **+5 × 11** | **145 €** | 75 € | 82,84 € | 🟢 81,0% |
| Fan with no reference yet | 15 € | 0 | — | 35 € | — | **35 €** | 20 € | 22,10 € | ⚪ incomplete |
| Screen + gift film, labour input 30 € | 46 € | 0 | Loja B 79,90 € → 66,42 / 74,41 € | 80 € | **−5** | **75 €** | 29 € | 34,00 € | 🟡 93,9% |
| Aftermarket screen at 150% | 50 € | 0 | — | 70 € | — | **70 €** | 20 € | 50,00 € | ⚪ incomplete |
| Labour only (cleaning, software) | — | 0 | — | 20 € | — | **20 €** | 20 € | 20,00 € | — |

### Typed total

The owner can type the total by hand (e.g. a round price agreed with the client). It **must be a multiple of 5 €**, is **not adjusted**, and labour is recomputed from it. The status and warnings still apply: typing 80 € on the screen + gift film quote gives labour 34 € and the alert "Preço acima da concorrência" (80 € > 79,90 €). Other warnings: "Lucro abaixo de 20 €" and "Mão de obra negativa" (total below the parts).

## The quote window

```mermaid
flowchart TD
  A([WO → 'Emitir orçamento']) --> B["Add parts: description, model, qty, base cost<br/>(purchase or stock) · price book entry found or created"]
  B --> C["Client price per line = margin rule<br/>auto / % / € / exact · rounded up to the euro"]
  C --> D{"Line ticked 'Oferta'?"}
  D -- yes --> E[Client price 0 · cost added to host line]
  D -- no --> F{"Reference prices for this part<br/>missing or older than 60 days?"}
  F -- yes --> F1["Inline prompt: Loja A / Loja B service price<br/>(optional, can skip)"]
  F -- no --> G
  F1 --> G
  E --> G["T0 = round up to 5 € (lines + shipping charged + labour 20 €)"]
  G --> H{"Complete reference?"}
  H -- no --> I["Total = T0 · status 'Sem referência completa'"]
  H -- yes --> J{"T0 vs target and ceiling<br/>(brackets on the cheapest shop's total)"}
  J -- "below target" --> K["+5 € repeatedly until the target<br/>never above the ceiling"]
  J -- "above ceiling" --> L["−5 € once, if profit stays ≥ 20 €"]
  J -- "between" --> M[Keep]
  K & L & M --> N["Labour shown = total − lines − shipping<br/>status 🟢 / 🟡 / 🔴"]
  I --> N
  N --> O[Internal panel: cost, margin € and %, profit, shop totals<br/>never shown to the client]
  O --> P{Send}
  P --> Q["WhatsApp text / summary with client prices only<br/>quote snapshot saved · price book updated · status → Aguarda Aprovação"]
```

When the client approves (`quote.approvedOn`), the quote lines become the WO's parts (state `planned`). Parts that are ordered or received later keep their **client price frozen** at the approved value. If a part ends up costing more or less, the margin absorbs the difference, unless the owner re-sends the quote. In a new quote, a part already bought uses its real cost.

More about the window:

- **Draft.** Leaving it keeps what was typed in `quoteDraft`, on the WO. Sending clears it.
- **Part brought by the client.** With a cost of 0 € the app proposes the exact price 0 €, instead of the 1 € minimum margin.
- **Two views.** `quote` is what the client can see and `quoteInternal` is the rest. The review screen and the WhatsApp text only receive the first. The explanation of the adjustment can speak of the profit, so it is inside the internal panel, closed by default.
- **Another quote** after an approval, a refusal and taking back an approval: [lifecycle](wo-lifecycle.md#transition-rules).

## Cancelled WO: what happens to the parts

When a WO is closed as cancelled and it has parts, the app **asks what to do with each part bought for this WO** (with "Guardar todas" and "Devolver todas"):

| Part origin | Choice | Effect | Counts in the loss |
|---|---|---|---|
| Taken from stock | (no question) | Goes back to stock at its cost | Nothing |
| Bought for this WO | **Guardar em inventário** | Enters stock with its units already expensed ([parts-and-stock.md](parts-and-stock.md#parts-kept-from-a-cancelled-wo)) | Its cost |
| Bought for this WO | **Devolver ao fornecedor** | Asks for the **return shipping** of each return shipment (one per supplier by default, more can be added) and the **expected refund** (default: the cost of its parts) | Its cost, minus the refund |
| Bought for this WO | **Decidir depois** | Nothing. The WO is marked "Peças por decidir" | Its cost |
| Still on its way | Any of the above, or cancel the order | Kept: enters stock when it arrives | Its cost, unless the order is cancelled |
| Not bought yet | (no question) | Leaves the WO | Nothing |

Labour is never charged and never counts. The WO then shows a **negative profit** with the calculation spelled out:

```
loss = purchased parts + shipping + return shipping − refunds
WO profit = − loss
```

| Vector case | Calculation | **WO profit** |
|---|---|---|
| Kept in inventory: screen bought (38,50 €) + shipping 6,17 €; adhesive was from stock | 38,50 + 6,17 + 0 − 0 | **−44,67 €** |
| Returned: screen + battery, same supplier, one return shipment of 4,50 € | 62,16 + 6,17 + 4,50 − 62,16 | **−10,67 €** |
| Returned: screen to Fornecedor A, battery to Fornecedor B (shipping 10,16 €, returns 4,50 € + 3,90 €) | 62,16 + 10,16 + 8,40 − 62,16 | **−18,56 €** |
| Mixed: battery kept in inventory, screen returned | 62,16 + 6,17 + 4,50 − 38,50 | **−34,33 €** |
| Returned with a 10% restocking fee (refund 34,65 €) | 38,50 + 6,17 + 4,50 − 34,65 | **−14,52 €** |
| Diagnosis only, nothing bought | 0 | **0 €** ("Sem custos") |

The expected refund counts at once. Finance is only told when it is marked as received, with the real amount. If the supplier gives back less, or nothing, the loss changes with it:

| Refund (parts 62,16 €, shipping 6,17 €, return 4,50 €) | **WO profit** |
|---|---|
| Expected or received, 62,16 € | −10,67 € |
| Received, 55,94 € | −16,89 € |
| None | −72,83 € |

The loss is **not stored**: whoever shows it adds up the parts and the returns, so it cannot be left behind. It is shown on the WO, with the calculation, and in "Concluídas" on the bench. `closure.undecidedParts` is the only summary, for the filter "Peças por decidir". It counts in the [profit of the month](#profit) of `closedOn`. Vectors: `tech-cancelled-parts.json`.

## Payments

| Kind | Effect on `paidCents` | Bridge event |
|---|---|---|
| `deposit` (Sinal) | + amount | `wo-{id}-pay-{n}`, `in` |
| `payment` | + amount | `wo-{id}-pay-{n}`, `in` |
| `refund` | − amount | `wo-{id}-pay-{n}`, `out` |

Payments live **inside the WO**, in the map `payments` (id → payment). What was paid, what is due and the state are always added up from it; `payment` is only the summary when the WO was last written. So a write sent twice changes nothing, two phones that record different payments keep both, and no counter can drift. The id is made of digits only (milliseconds and three random digits) and is the first `n` of its event, so two phones without a connection never choose the same one.

- **Overpaid**: warned and accepted. The WO is paid and the profit does not change.
- **Refund, correction or annulment** that would leave the client with more money back than was paid: refused.
- **Annulled** (`annulledAt`): stays in the list and no longer counts.
- **Deposit or payment**: what comes in before the repair is ready is proposed as a deposit.

**What each change does to the bridge** (vectors: `tech-payments.json`):

| Change | Event `pending` | Event `confirmed` or `dismissed` |
|---|---|---|
| Amount, date, method with another source, or in ↔ out | The same event with the new values | Reversal `{event}-rev-1` + new event with the next `n` |
| Annulled | The same event, `dismissed` | Reversal only |
| Only the kind (deposit ↔ payment), or a method with the same source | Nothing | Nothing |

The reversal is a transaction on the server: it needs a connection, and two phones cannot both reverse. If Finance confirms while a phone without a connection rewrites the event, the rules refuse the WO and the event together and the app explains it. On the Hub every payment is a server transaction, so it always needs a connection.

**Method → funding key** (Tech settings): Numerário → `cash`; MB Way → `checking`; Transferência → `checking`.

```
paid = Σ deposits + Σ payments − Σ refunds
open/delivered WO:  paid    if final price known and paid ≥ final
                    unpaid  if paid ≤ 0
                    partial otherwise (incl. a deposit before approval)
closed (cancelled): settled          if paid = 0
                    depositToRefund  if paid > 0   → alert "Sinal por devolver"
```

| Vector case | Final | Payments | Status | Due |
|---|---|---|---|---|
| No payments | 70 € | — | Por pagar | 70 € |
| Deposit before approval | — | sinal 20 € | Parcial / Sinal | — |
| Deposit + partial | 70 € | 20 + 30 | Parcial | 20 € |
| Full | 70 € | 20 + 50 | Pago | 0 |
| Overpaid and refunded | 70 € | 75 − 5 | Pago | 0 |
| Closed (cancelled), deposit kept | — | sinal 20 € | **Sinal por devolver** | — |
| Closed (cancelled), deposit refunded | — | 20 − 20 | **Sem valor a cobrar** | — |

## Profit

| Level | Formula | Counted on |
|---|---|---|
| Per WO (internal) | `final − parts cost (incl. gifts) − shipping cost` = parts margins + labour + rounding of shipping | Shown from `delivered` (before that: "lucro previsto") |
| Closed (cancelled) WO | `− loss` = −(parts + shipping + return shipping − refunds) | `closedOn` |
| Month / year | revenue − parts cost − shipping − warranty costs (rework and supplier claims) − cancelled-WO losses − consumables & tools | `deliveredOn`; losses on `closedOn`; consumables & tools on `spentOn` |
| Average per WO | margin of WOs delivered in the period (− warranty costs booked in it) / delivered count | Excludes cancelled-WO losses and consumables & tools |

The cost of the parts is the **real** one as soon as they are bought ([rules](parts-and-stock.md#what-a-repair-costs)). A part added outside the quote lowers the profit and not the price.

A part kept in inventory from a cancelled WO was already counted in that WO's loss, so a later WO that uses it counts **0** for that unit (the client price still uses its real cost).

| Month (vectors) | Delivered | Revenue | Parts cost | Warranty | Cancelled losses | Consumables & tools | **Net profit** | Avg / WO |
|---|---|---|---|---|---|---|---|---|
| 2026-03 | 3 + 1 cancelled (keyboard 12,00 € kept in inventory) | 255,00 € | 133,19 € | 0 | 12,00 € | 2,94 € | **106,87 €** | 40,60 € |
| 2026-04 | 2 (one uses the kept keyboard: cost 0) + 1 cancelled (parts returned) | 45,00 € | 0 | 15,00 € | 10,67 € | 5,27 € | **14,06 €** | 15,00 € |

**The totals of a month are not stored.** The app already has every WO and every consumable or tool on the phone, so `domain/profit` works them out each time. Nothing has to be reversed when a delivery is undone, a date is corrected or a WO is reopened.

| Case | Rule |
|---|---|
| Delivered, not paid yet | Counts whole in the month of `deliveredOn` |
| Bought during a return in warranty | `warrantyCost` of the WO (`partsCents`, `shippingCents`) keeps that share of its costs. It counts in the month of `redeliveredOn`, and nowhere while the WO is still in Em Garantia. With two returns, both count in the month of the last delivery |
| Claim to a supplier | Return shipping in the month it was paid; refunds, as a negative cost, in the month they were received ([rules](suppliers-and-warranty-claims.md#money-and-profit)). The month can end with a negative "Garantias" |
| Reopened after a cancellation | Return shipping less refunds joins the shipping of the delivery month |
| Cancelled, parts not decided | The whole cost counts, and the screen says that it can change |
| Costs of a WO | The ones stored in the WO, written again with every change of its parts ([parts](parts-and-stock.md)) |
