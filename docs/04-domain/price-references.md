# Price book and reference shops

> Requirements: RF-TECH-65, 68, 69 · Gherkin: ORC-11…14, ORC-24, ORC-28…30 · Vectors: `tech-pricing.json` (`quotes[].lines[].priceRef`). How the comparison changes the total: [pricing](pricing-payments-profit.md#totals-multiples-of-5--and-the-competitor-adjustment).

## Why

The owner checks the prices of two reference shops before quoting. Writing them down once, per part and model, turns that habit into data: every quote is compared automatically, and over time the book shows how part costs and shop prices move.

The reference shops sell a **service** (part + labour), so their price is compared with the **final total** of the quote, never with a single part price.

## Reference shops

Configured in Tech settings (`tech/main.pricing.referenceShops`). The public docs and fixtures use generic names; the real shop names exist only in the owner's data.

| `id` | Name (docs / fixtures) | `includesLabor` | Active |
|---|---|---|---|
| `shopA` | Loja A | `true` | yes |
| `shopB` | Loja B | `true` | yes |

More shops can be added later. A shop marked `includesLabor: false` (parts-only sellers) is not used in the total comparison.

## The book is fed by every quote

```mermaid
sequenceDiagram
  autonumber
  actor O as Owner
  participant Q as Quote window
  participant PB as priceBook (Firestore, offline cache)
  O->>Q: Adds a part (description, model, part type, cost)
  Q->>PB: Find entry by partKey
  alt entry exists
    PB-->>Q: Entry (last cost, last margin, shop prices + dates, comparable)
  else new part
    Q->>PB: Create entry (comparable = true unless the part type is an accessory)
  end
  alt a comparable shop price is missing or older than 60 days
    Q->>O: Inline prompt "Preço na Loja A / Loja B" (optional)
    O->>Q: Types the service price (or leaves it empty)
    Q->>PB: competitors.shopX = {priceCents, observedOn} + observation appended
  end
  Q->>Q: PricingEngine: total, adjustment to the bracket target, status
  O->>Q: Enviar orçamento
  Q->>PB: lastCostCents, lastClientUnitCents, lastMargin, lastStatus, lastQuotedOn, quotedIn ∪ {WO}
```

- **Every part line in a quote** creates or updates an entry, including gifts and parts taken from stock. Gifts update the cost history only; they never ask for shop prices.
- Updates are written in the same batch as the quote snapshot, so in the app they work offline and sync later. The Hub writes them in the transaction of the quote, only with a connection.
- **The id of an entry is its `partKey`** (with `/` as `-`), so the same part created on two devices without a connection is one entry. Prices are merged shop by shop.
- The prompt never blocks: skipping leaves the comparison **incomplete** for that quote.

## Matching a part to an entry

```
partKey = normalise(deviceCategory) | normalise(model) | partType                  when partType is not accessory or other
partKey = normalise(deviceCategory) | normalise(model) | normalise(description)   otherwise
normalise = lower case, accents removed, spaces collapsed, trimmed
```

| Part type (`partType`) | PT-PT label | `comparable` by default |
|---|---|---|
| `display` | Ecrã | yes |
| `battery` | Bateria | yes |
| `chargePort` | Conector de carga | yes |
| `backCover` | Tampa traseira | yes |
| `camera` | Câmara | yes |
| `speaker` | Altifalante / auricular | yes |
| `keyboard` | Teclado | yes |
| `fan` | Ventoinha | yes |
| `accessory` | Acessório (adesivo, parafusos, película) | **no** |
| `other` | Outro (texto livre) | yes |

`accessory` and `other` use the description because very different parts share the type (a film and an adhesive).

The owner can change `comparable` per entry. The app proposes the parts already used in the same model. Two entries can be [merged](#merging-two-entries) in the Hub.

## Data

`tech/main/priceBook/{entryId}` (schema in [castros-hub firestore-schema](https://github.com/castros-labs/castros-hub/blob/main/docs/03-data/firestore-schema.md)):

| Field | Notes |
|---|---|
| `partKey`, `deviceCategory`, `model`, `partType`, `description` | Identity of the part |
| `comparable` | Included in the competitor comparison |
| `competitors` | Map `shopId → {priceCents, observedOn, note?}`: the latest service price per shop |
| `lastCostCents`, `lastClientUnitCents`, `lastMargin`, `lastStatus`, `lastQuotedOn` | Fed by quotes. **Internal only**. `lastStatus` is the comparison of the last quote, for the filter "Acima da concorrência" |
| `quotedIn` | Ids of the WOs quoted with it (`arrayUnion`): a quote sent twice counts once |
| `observations/{id}` | Append-only history, one a day: `cost-{woId}-{date}` and `{shopId}-{date}`. `{kind: "competitor" \| "cost", shopId?, priceCents, observedOn, woId?}` |

A stale price (`observedOn` older than `referenceStaleAfterDays`, default 60) is still used in the comparison, but is flagged "desatualizado" and triggers the prompt.

## The Preços screen

In the app, Mais → **Preços de referência**. In the Hub, Tech → **Preços**.

- List by model and part with the latest cost, client price, and Loja A and Loja B prices. The Hub also shows the day of each price and how the last quote compared with the shops (`lastStatus`).
- Filters: **Sem referência**, **Desatualizados**, **Acima da concorrência** (the last quote with that part was above a shop). By part type and device category, in the Hub.
- Entry detail: editable shop prices and `comparable` toggle. A price typed in this screen counts as seen today and adds an observation; 0 or empty takes the price out of the entry and leaves the history.

Only in the Hub, and only with a connection:

- **"Atualizar preços"**: the shop prices of several parts are typed in the list and saved together. Each part is one transaction: if another device changed one of its prices meanwhile, only that part is not saved, and the Hub says which.
- **Chart** of the cost and of two shops at a time, with every observation in a table.
- **CSV** of what the list shows. It has the costs: it is only for the owner.

### Merging two entries

For the same part written in two ways ("Marca A X10" and "MarcaA X10"), within the same device category. The owner chooses which one stays, sees the result first, and **there is no way back**.

| What | Result |
|---|---|
| Identity, `comparable` | Of the entry that stays |
| `competitors` | The newest price of each shop |
| `lastCostCents`, `lastQuotedOn` | Of the entry with the most recent quote |
| `lastClientUnitCents`, `lastMargin`, `lastStatus` | The same one, unless its last quote was a gift, which has no client price |
| `quotedIn`, `observations` | Of both. Two observations with the same id: the one of the entry that stays |
| WOs, quotes, stock | Not changed |

The other entry is deleted, with an audit entry, and leaves the phones too. A long history moves in parts of 200 observations; if the connection fails halfway, merging again finishes it. **The old name is not remembered:** a quote that uses it again creates the entry again. To avoid that, correct the model in the device.

A phone without a connection that corrects an entry already merged leaves an incomplete one with the old name. The next quote with that part completes it.

## Out of scope

- **No automatic price collection.** Shop websites are not scraped: it would be fragile, could break the shops' terms of use, and needs a backend that the 0 €/month constraint does not allow. Prices are typed by the owner. A future AI agent could suggest prices from a link or screenshot ([castros-hub roadmap](https://github.com/castros-labs/castros-hub/blob/main/docs/07-roadmap.md#future-ideas--ai-agents-exploration)).
- The book never reaches the client: no shop names or prices appear in PDFs or messages.
