# Work order lifecycle

> Requirements: RF-TECH-06…15, 78, 82. Parts and orders: [suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md). Numbering: [castros-hub seq-wo-numbering](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-wo-numbering.md).

## States

| State (`status`) | PT-PT label | Meaning |
|---|---|---|
| `received` | Receção | Device received, problem and damage recorded |
| `diagnosing` | Em Diagnóstico | Being diagnosed (pre-repair test usually here) |
| `awaitingApproval` | Aguarda Aprovação | Quote sent (free), waiting for the client |
| `awaitingParts` | Aguarda Peças | At least one part is pendente de compra or encomendada |
| `awaitingRepair` | Aguarda Reparação | All parts received (or taken from stock), waiting for bench time |
| `repairing` | Em Reparação | Work in progress |
| `ready` | Pronta | Repaired and **final tests done**, waiting for pick-up |
| `delivered` | Entregue | Returned to the client after repair (profit date) |
| `closed` | **Concluída** | Finished **without repair**: always with the note **"Cancelada"** and a **reason** (e.g. client declined the quote, no repair possible, part unavailable, client gave up) |
| `inWarranty` | Em Garantia | Reopened within the repair warranty |

**Quotes are free:** a closed (cancelled) WO never charges anything. If parts were bought for it, it shows a **negative profit** (see [cancelled WO](pricing-payments-profit.md#cancelled-wo-what-happens-to-the-parts)).

## State diagram

```mermaid
stateDiagram-v2
  [*] --> received: Nova WO
  received --> diagnosing
  diagnosing --> awaitingApproval: quote issued
  awaitingApproval --> awaitingParts: approvedOn, parts to buy
  awaitingApproval --> awaitingRepair: approvedOn, all parts in hand
  awaitingParts --> awaitingRepair: last part rececionada (automatic)
  awaitingParts --> awaitingApproval: new quote + motivo
  awaitingRepair --> awaitingApproval: new quote + motivo
  repairing --> awaitingApproval: new quote + motivo
  awaitingRepair --> repairing: owner starts
  repairing --> ready: resolution set
  ready --> delivered: final price set
  delivered --> ready: Voltar atrás + motivo
  received --> repairing: skip (simple job)
  received --> ready: skip (e.g. software, cleaning)
  diagnosing --> repairing: skip approval (small job)
  diagnosing --> ready: skip

  received --> closed: Cancelada + motivo
  diagnosing --> closed: Cancelada + motivo
  awaitingApproval --> closed: client declined the quote
  awaitingParts --> closed: part unavailable / gave up
  awaitingRepair --> closed: Cancelada + motivo
  repairing --> closed: no repair possible
  ready --> closed: Cancelada + motivo
  closed --> received: Reabrir (back to previous state)

  delivered --> inWarranty: within repairWarranty.until
  inWarranty --> ready: rework done
  inWarranty --> delivered: Voltar atrás + motivo
  delivered --> [*]
  closed --> [*]

  note right of closed
    "Concluída · Cancelada: motivo"
    no charge (quotes are free)
    profit = − (parts bought + shipping
    + return shipping − refunds)
  end note
```

## Transition rules

| Rule | Detail |
|---|---|
| Forward skips | From any main state to **any later** main state (e.g. `received → ready` for a 5-minute job) |
| Step back | To the **immediately previous** main state, with a mandatory reason (kept in `statusHistory`). From `delivered` to `ready` it clears `deliveredOn` and `repairWarranty.until`. From `inWarranty` to `delivered` it takes 1 from `warrantyReopenCount`. After a return in warranty the path is only `inWarranty → ready → delivered` |
| Undo | Every change offers "Desfazer" for a few seconds: the WO goes back to what it was and the entry leaves the history. Not offered again once another change arrived. Nor when the change sent parts back to the supplier: Finance was already told |
| Two devices | If both change the state, both entries stay in the history and the last one to reach the server is the state of the WO. Other fields: only those that changed are written. The Hub refuses its own change when the WO is no longer as the owner saw it; a phone without a connection does not know, so its state still wins when it arrives |
| `→ awaitingApproval` | Requires a quote issued from the [quote window](pricing-payments-profit.md#the-quote-window) (snapshot of lines, labour, total, `sentOn`, channel). Choosing the state opens the window. Correcting a quote still waiting changes neither the state nor the history |
| New quote | Up to `repairing`. If one was already approved it needs a reason, the history keeps `Novo orçamento (antes 70 €): motivo`, and the approved one is kept in `previousQuote` with the state it had. The price and the parts of the WO stay as approved until the client answers |
| Client declines | `closed` with the reason "Cliente recusou o orçamento" already chosen or, when there is a `previousQuote`, **"Repor o aprovado"**: that quote and that state come back |
| Approval taken back | A step back to `awaitingApproval` clears `approvedOn` and the final price. Parts not bought yet leave the WO; parts from the stock go back to it; parts bought or already here stay as a cost, marked `isDropped`, until a quote with them is approved |
| Leaving `awaitingApproval` forward | Sets `quote.approvedOn` (today, editable). Quote lines become WO parts (`planned`, Pendente de compra; "Já a tenho" and stock parts are `received`, and stock parts leave the stock now), and the total becomes the final price. A WO that was in this state without a quote can also move on. The WO goes to **Aguarda Peças** if any part still has to be bought or arrive, otherwise to **Aguarda Reparação** |
| `awaitingParts → awaitingRepair` | **Automatic** when the last part is received (status history: "Todas as peças rececionadas"), with "Desfazer". Manual move allowed with a reason |
| `→ ready` | `resolution` required. The parts that are here become Instalada; "Desfazer" puts them back. The same on a direct delivery |
| `→ delivered` | Final price defined (multiple of 5 €, 0 allowed): the approved total, which can be changed, or typed by hand when there was no quote. `deliveredOn = today` (editable), `repairWarranty.until` computed, offers the service-summary PDF and to record the payment |
| `→ closed` | Only for a WO that was never delivered. Reason picked from a list or typed. Parts taken from stock go back to it, and parts not bought yet leave the WO. For **each part bought for this WO** the app asks: **"Guardar em inventário"** or **"Devolver ao fornecedor"** (then the return shipping of each shipment and the expected refund), or **"Decidir depois"**. It shows the loss before confirming: `peças + portes + portes de devolução − reembolsos`. Stored as `closure = {outcome: "cancelled", reason, closedOn, undecidedParts}`; the returns are in `returnShipments`, on the WO ([details](pricing-payments-profit.md#cancelled-wo-what-happens-to-the-parts)). If a deposit exists, the app proposes the refund (otherwise alert "Sinal por devolver") |
| Reabrir (`closed → previous`) | Reverses the closure. Parts kept in inventory come back to the WO with their original cost, if still in stock; parts that went back to stock leave it again; parts returned to the supplier stay returned, and their return shipping and refund stay as WO costs. The app says before which parts do not come back ([details](parts-and-stock.md#reopening-a-cancelled-wo)) |
| `→ inWarranty` | Only from `delivered` with `today ≤ repairWarranty.until` (otherwise explicit override). Asks **"É necessário o código de desbloqueio para verificar a anomalia?"** (shows the stored code right away, as text or as the drawn pattern, with "Ainda é este?", or asks for it; "Não" is recorded in the history) ([device-passcode.md](device-passcode.md#warranty-returns)). If a part is at fault, a supplier claim with the **mandatory anomaly video** is opened from the part ([suppliers-and-warranty-claims.md](suppliers-and-warranty-claims.md#claims-rma)). No charge by default. New parts and shipping are **warranty cost** in the re-delivery month. `warrantyReopenCount += 1` |
| Delivery after warranty | `deliveredOn` (profit date) and the final price stay; `redeliveredOn = today` (editable). Asks **"Foi substituída alguma peça?"** (mandatory): "Não" keeps `repairWarranty.until`; "Sim" counts the same days again from `redeliveredOn` |
| Deleting | Only in `received`, for a WO created by mistake, without money recorded (its payments are annulled first), with a connection and a confirmation. Audited without personal data; the number is not used again; the client and the device stay. Later than that, conclude it as cancelled. The client and the device of a WO are never swapped: delete it and create another |
| Every transition | `statusHistory += {status, at, note?}` (≤ 50), `lastStatusChangeAt = now`, `publicTrackingPending` set ([public site](public-site.md#tracking), from S2), alerts rescheduled. The [profit of the month](pricing-payments-profit.md#profit) follows by itself: nothing is stored for it |
| Offline | In the app everything works offline except assigning the final number (done at the next sync). The Hub writes only with a connection |

## Activity — delivering a WO

```mermaid
flowchart TD
  A([Owner taps 'Entregar']) --> B{final price set?}
  B -- no --> B1["Open quote window<br/>(parts with margin + labour)"] --> B
  B -- yes --> C["Batch: status delivered · deliveredOn today<br/>repairWarranty.until = deliveredOn + days<br/>statusHistory · alerts"]
  C --> D{payment.status = paid?}
  D -- no --> E["Offer 'Registar pagamento'<br/>method → fundingKey → bridge event"]
  E --> F
  D -- yes --> F{Generate service summary?}
  F -- yes --> G["PDF with client prices only<br/>share sheet + Drive queue"]
  F -- no --> H([Done])
  G --> H
  E -. still unpaid .-> I[["Alert 'Entregue por pagar'"]]
```

## Numbering summary

| Situation | Number |
|---|---|
| Created in the app, with or without a connection | `woNumber = null`, `provisionalNumber = WO-TMP-XXXX` (4 random chars of `0-9A-Z`) |
| As soon as the server has it | Transaction, one WO at a time, oldest first: `counters/workOrders.next` n → n+1, `woNumber = WO-` + n zero-padded to 4 (`WO-0042`; `WO-10000` after 9999) |
| Created in the Hub (only with a connection) | The final number at once: the same transaction creates the WO and moves the counter. It also gets a `provisionalNumber`, which is never shown |
| Start value | `counters/workOrders.next`, chosen in Definições (any value ≥ 1) while no WO has a number |
