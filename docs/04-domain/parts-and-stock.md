# Parts and stock

> Requirements: RF-TECH-16…22, 70, 71 · Vectors: `tech-stock.json`. Orders, suppliers, supplier warranty and claims: [suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md) (`tech-warranty.json`). Client prices and margins: [pricing](pricing-payments-profit.md). Consumables and tools: [own tab](consumables-and-tools.md).

## Parts per WO

| Field | Notes |
|---|---|
| `source` | `purchase` (bought for this WO) or `stock` (taken from stock at average cost) |
| `supplierId`, `supplierName`, `description`, `quantity`, `unitCostCents`, `shippingCents` | **Base cost** (what the owner pays). Cost 0 with shipping > 0 is allowed (return/shipping-only line). `supplierName` is a snapshot for history |
| `partType`, `priceBookId` | Part type and link to the [price book](price-references.md) entry |
| `margin` | `{mode: auto \| percent \| amount \| price, value, profileId}`: internal only |
| `clientUnitCents` | Client price frozen when the quote is approved (cost + margin, rounded up to the euro). **Never** exposed with the cost |
| `isGift`, `giftHostPartId` | Gift line shown as "Oferta" (0 €); its cost is in the host line's base |
| `state` | `planned` Pendente de compra → `ordered` Encomendada → `received` Rececionada → `installed` Instalada; stock parts start `received`; on a cancelled WO: `keptInInventory`, `returnedToSupplier` or `backToStock` ([order tracking](suppliers-and-warranty-claims.md#part-order-tracking)) |
| `orderedOn`, `orderRef`, `trackingNumber`, `expectedOn`, `receivedOn`, `installedOn` | Order tracking; `receivedOn` starts the supplier warranty |
| `warranty`, `warrantyUntil` | Term from the supplier (`{unit, value}` or none, editable) and the computed end date |
| `warrantyClaim` | RMA record ([claims](suppliers-and-warranty-claims.md#claims-rma)) |
| `replacesPartId` | Set on a replacement part received under a supplier claim |
| `fundingKey` | Where the money came from (bridge event `part-{partId}`, `out`). Not used for `stock` parts (already paid when the lot came in) |
| `invoice` | `DriveFileRef` (photo or PDF in `Tech/WO/{woNumber}/`) |

Every add, edit or delete updates the WO's `partsCostCents`, `partsClientCents` and `shippingCostCents` with `increment()`. If the WO is already delivered, `monthlyStats` of the delivery month is updated too.

### Supplier warranty and claims

The warranty counts from the part's **reception**, with the supplier's term. Claims (RMA), exceptions within 30 days of expiry, return shipping with tracking and shipping refunds are in [suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md). The dashboard lists "Peças ainda na garantia do fornecedor", useful when a part fails after the repair.

## Simple stock (weighted average cost)

```mermaid
flowchart LR
  IN["Lot in<br/>qty q, unit cost c"] -->|"avg = round((Q·avg + q·c)/(Q+q))<br/>Q += q"| ITEM(("Stock item<br/>Q, avg"))
  ITEM -->|"out to WO: Q −= q<br/>part cost = q × avg"| WO["WO part (source: stock)"]
  ADJ["Adjust (breakage, count)"] -->|"Q ± n, avg unchanged"| ITEM
  IN -. "bridge stk-{movementId} out" .-> FIN["castros-finance pending"]
```

| Vector step | Q | Average | Charged to WO |
|---|---|---|---|
| In 10 × 0,53 € | 10 | 0,53 € | — |
| Out 1 → WO w7 | 9 | 0,53 € | 0,53 € |
| In 5 × 0,80 € | 14 | **0,63 €** | — |
| Out 2 → WO w8 | 12 | 0,63 € | 1,26 € |
| Adjust −1 (broken) | **11** | 0,63 € | — |

- `quantityOnHand` changes with `increment()`, so offline consumption on two devices adds up correctly.
- The average is recomputed on an `in` movement from the cached item. Single-owner concurrency makes conflicts very unlikely. A "Recalcular a partir dos movimentos" action rebuilds Q and the average from `stockMovements` if needed.
- Negative stock is allowed with a warning (a count adjustment fixes it later).
- A part **taken from stock** for a WO that is then cancelled goes back with an `in` movement at the cost it left with.

## Parts kept from a cancelled WO

When a cancelled WO's bought part is kept ("Guardar em inventário"), its cost is already in that WO's **loss**. To avoid counting it twice:

- It enters stock with an `in` movement flagged **`costAlreadyExpensed`** and the item's `expensedQuantity` goes up.
- It still counts in the weighted average, which is the **pricing cost**: the next client is quoted on the real value of the part.
- The next consumption takes expensed units **first**, and those units cost **0** in that WO's profit. The part line shows "custo já contabilizado na WO-0007".

| Vector step | Q | Average | Expensed | Cost in WO profit |
|---|---|---|---|---|
| In 2 × 12,00 € | 2 | 12,00 € | 0 | — |
| In 1 × 12,00 € kept from cancelled WO w4 | 3 | 12,00 € | **1** | — |
| Out 1 → WO w8 | 2 | 12,00 € | 0 | **0** (client priced on 12,00 €) |
| Out 1 → WO w9 | 1 | 12,00 € | 0 | 12,00 € |

A part kept in inventory needs no bridge event: the money already left when it was bought for the cancelled WO.

## Parts returned to the supplier

Each return creates a `returnShipment` in the WO closure: supplier, the parts it carries, the return shipping (an `out` bridge event `wo-{id}-ret-{n}`) and the refund received (an `in` bridge event `wo-{id}-rfd-{n}`, to the part's original `fundingKey`). By default there is one shipment per supplier; the owner can split it when the supplier needs separate parcels.
