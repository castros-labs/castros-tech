# Parts and stock

> Requirements: RF-TECH-16…22, 70, 71 · Vectors: `tech-part-orders.json`, `tech-stock.json`, `tech-cancelled-parts.json`. Orders, suppliers, supplier warranty and claims: [suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md) (`tech-warranty.json`). Client prices and margins: [pricing](pricing-payments-profit.md). Consumables and tools: [own tab](consumables-and-tools.md).

## Parts per WO

| Field | Notes |
|---|---|
| `source` | `purchase` (bought for this WO) or `stock` (taken from stock at average cost) |
| `stockItemId`, `stockMovementId` | The item it came from or went to, and its last movement there. The next movement takes its id from this one |
| `expensedUnits`, `expensedWoIds` | Units that cost 0 here, because a cancelled WO already counted them, and which WOs those can be |
| `keepOnArrival` | On its way when the WO was cancelled, and to be kept: it enters stock when it arrives |
| `supplierId`, `supplierName`, `description`, `quantity`, `unitCostCents`, `shippingCents` | **Base cost** (what the owner pays). Cost 0 with shipping > 0 is allowed (return/shipping-only line). `supplierName` is a snapshot for history |
| `partType`, `priceBookId` | Part type and link to the [price book](price-references.md) entry |
| `margin` | `{mode: auto \| percent \| amount \| price, value, profileId}`: internal only |
| `clientUnitCents` | Client price frozen when the quote is approved (cost + margin, rounded up to the euro). **Never** exposed with the cost |
| `isGift`, `giftHostPartId` | Gift line shown as "Oferta" (0 €); its cost is in the host line's base |
| `state` | `planned` Pendente de compra → `ordered` Encomendada → `received` Rececionada → `installed` Instalada; stock parts start `received`; on a cancelled WO: `keptInInventory`, `returnedToSupplier` or `backToStock` ([order tracking](suppliers-and-warranty-claims.md#part-order-tracking)) |
| `orderedOn`, `orderRef`, `trackingNumber`, `expectedOn`, `receivedOn`, `installedOn` | Order tracking; `receivedOn` starts the supplier warranty |
| `warranty`, `warrantyUntil` | Term from the supplier (`{unit, value}` or none, editable) and the computed end date |
| `isExtra`, `isWarrantyWork` | Added outside the quote (the second one while the WO is in Em Garantia): a cost of the owner, never charged |
| `isDropped` | Bought or received, but not in the quote approved last: a cost that is not charged |
| `replacesPartId` | Set on a replacement part received under a [supplier claim](suppliers-and-warranty-claims.md#claims-rma), which is a document of its own (`tech/main/claims/{partId}`) |
| `fundingKey` | Where the money came from (bridge event `part-{partId}`, `out`). Empty when it was already paid: no event. Not used for `stock` parts (already paid when the lot came in) |

Every change writes the WO's `partsCostCents` and `shippingCostCents` again, as the sum of its parts. Two phones without a connection can leave them behind, so the page of the WO adds up the parts. The [profit of the month](pricing-payments-profit.md#profit) uses the stored costs, which the next change of any part puts right. The share bought during a return in warranty (`isWarrantyWork`) is also written apart, in `warrantyCost`.

### What a repair costs

| Amount | Rule |
|---|---|
| Parts | Σ `unitCostCents × (quantity − expensedUnits)` of every part that was not deleted, except the ones that went back to stock. A bought part has its **real cost**; the others have the cost of the quote |
| Shipping of the quote's parts | What was paid. While one of them is still to buy, or none was bought here, at least the shipping of the quote |
| Shipping of extra and dropped parts | Always added |
| Returns to a supplier | Return shipping − refunds (received, or still expected). They also count if the WO is reopened |

### Supplier warranty and claims

The warranty counts from the part's **reception**, with the supplier's term. Claims (RMA), exceptions within 30 days of expiry, return shipping with tracking and shipping refunds are in [suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md). The dashboard lists "Peças ainda na garantia do fornecedor", useful when a part fails after the repair.

## Invoice of the supplier

Optional, for every purchase: parts of a WO, a lot, or a [consumable or tool](consumables-and-tools.md). It is a document of its own (`tech/main/invoices`), and not a field of the purchase: one invoice can be of several parts, and a movement of stock never changes. Reference results: `tech-documents.json`.

| Topic | Rule |
|---|---|
| When | With the purchase, or later on its page |
| Paper | The camera of the phone, a photo for each page (at most 10), in one PDF, readable and without location. An image from a file is treated the same way |
| PDF | Kept as it is, up to 5 MB |
| Several parts | An order or purchase links it to all its parts. Later, the app proposes the parts bought together: same supplier, day and order number |
| Limit | 5 for each purchase |
| Folder | `Tech/WO/{woNumber}/`, `Tech/Stock/{year}/` or `Tech/Consumiveis/{year}/`, with the year of the purchase. Correcting the purchase later neither moves nor renames it |
| Annulled purchase | The part leaves the invoice. With no other part it goes to the trash of the Drive (30 days). The same for an annulled lot, and for a deleted expense once "Desfazer" is gone |
| Client and Finance | Never in the PDFs of the client, never sent to Finance |

A WO with purchases cannot be deleted, so its invoices never stay behind.

## Simple stock (weighted average cost)

One item per part type and model, with the same key as the [price book](price-references.md). A kept part joins the item that is already there.

```mermaid
flowchart LR
  IN["Lot in<br/>qty q, total paid T"] -->|"c = round(T/q)<br/>avg = round((Q·avg + q·c)/(Q+q))<br/>Q += q"| ITEM(("Stock item<br/>Q, avg"))
  ITEM -->|"out to WO: Q −= q<br/>unit cost = avg"| WO["WO part (source: stock)"]
  ADJ["Adjust (breakage, count)"] -->|"Q ± n, avg unchanged"| ITEM
  IN -. "bridge stk-{movementId} out, T" .-> FIN["castros-finance pending"]
```

| Vector step | Q | Average | Charged to WO |
|---|---|---|---|
| In 10 × 0,53 € | 10 | 0,53 € | — |
| Out 1 → WO w7 | 9 | 0,53 € | 0,53 € |
| In 5 × 0,80 € | 14 | **0,63 €** | — |
| Out 2 → WO w8 | 12 | 0,63 € | 1,26 € |
| Adjust −1 (broken) | **11** | 0,63 € | — |

- **A lot** is typed as quantity and **total paid, shipping included**: 10 for 6,50 € cost 0,65 € each. Finance receives the total. "Já estava paga" creates no event.
- **When a part leaves:** when the client approves the quote, or at once if it is added outside it. Sending a quote takes nothing.
- **When it comes back**, at the cost it left with: approval taken back, a new quote without it, "Devolver ao stock", or a cancelled WO.
- **Not enough:** the app warns and goes on. The quantity gets negative until it is counted ("Acertar quantidade").
- **Movements are only created.** They are never changed or deleted, also by the rules of Firestore. Taking one back is another movement, with `undoes`.
- **Annulling a lot** needs a connection, because the average is computed again from all the movements. If Finance already handled it, it creates a reversal.
- **Low stock:** `quantityOnHand ≤ lowStockThreshold`, when the item has one.

**Without a connection and on two phones**

- `quantityOnHand` and `expensedQuantity` change with `increment()`, so movements of two devices add up.
- The id of a movement of a part is `{partId}-{n}`. If two phones approve the same quote, the server takes the first and refuses the other batch whole, so the part leaves only once. The same happens to a batch whose answer was lost and is sent again.
- The average, and which units cost 0, come from the copy on the phone and may be behind. **"Recalcular"**, on the item, adds everything up again from its movements.

## Parts kept from a cancelled WO

When a cancelled WO's bought part is kept ("Guardar em inventário"), its cost is already in that WO's **loss**. To avoid counting it twice:

- It enters stock with an `in` movement whose units are all in **`expensedUnits`**, and the item's `expensedQuantity` goes up. `expensedWoIds` keeps which WOs they came from (the last 20).
- It still counts in the weighted average, which is the **pricing cost**: the next client is quoted on the real value of the part.
- The next consumption takes expensed units **first**, and those units cost **0** in that WO's profit. The part line shows "Custo já contabilizado na WO-0007". If the item has units from more than one WO, it names them all.
- An adjustment only takes them when nothing else is left.

| Vector step | Q | Average | Expensed | Cost in WO profit |
|---|---|---|---|---|
| In 2 × 12,00 € | 2 | 12,00 € | 0 | — |
| In 1 × 12,00 € kept from cancelled WO w4 | 3 | 12,00 € | **1** | — |
| Out 1 → WO w8 | 2 | 12,00 € | 0 | **0** (client priced on 12,00 €) |
| Out 1 → WO w9 | 1 | 12,00 € | 0 | 12,00 € |

A part kept in inventory needs no bridge event: the money already left when it was bought for the cancelled WO.

The **predicted** profit in the quote window still counts the average cost of these units. The WO counts 0 once the part leaves the stock.

## Parts returned to the supplier

Each return is an entry of the map `returnShipments` **of the WO**, and not of its closure, so it survives "Reabrir". By default there is one per supplier; the owner can split it when the supplier needs separate parcels.

| Field | Notes |
|---|---|
| `supplierId`, `supplierName`, `partIds`, `sentOn`, `trackingNumber` | What was sent, and to whom |
| `shippingCents`, `shippingFundingKey` | Return shipping. Bridge event `wo-{id}-ret-{n}`, `out`, unless it was already paid |
| `refund` | `expected` → `received`, or `none` ("Não vai haver reembolso") |
| `refundCents`, `refundedOn`, `refundFundingKey` | While `expected`: what the supplier should give back (default: the cost of the parts), which already counts in the loss. When `received`: the real amount, date and account, and the bridge event `wo-{id}-rfd-{n}`, `in` |

- "Corrigir devolução", "Afinal não recebi" and "Anular devolução" follow the [common rule of the bridge](pricing-payments-profit.md#payments): an event that Finance already handled gets a reversal, with a connection.
- A shipment whose refund was received is not annulled before "Afinal não recebi".

## Reopening a cancelled WO

| Part | What happens |
|---|---|
| Went back to stock | Leaves the stock again, at today's average |
| Kept, and still in stock | Leaves the stock and returns to the WO with its original cost |
| Kept, and already used in another WO | Stays a cost of this WO. The app says so before reopening |
| Returned | Stays returned. Its shipping and refund stay in the cost of the WO |
| On its way | Still on its way |
