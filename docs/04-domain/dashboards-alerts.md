# Dashboards and alerts

> Requirements: RF-TECH-51…55, 65, 68, 70, 73, 85, 86, 89…92 · Daily "Hoje" screens: [castros-hub 08-daily-dashboards](https://github.com/castros-labs/castros-hub/blob/main/docs/08-daily-dashboards.md) · Vectors: `tech-profit.json`, `tech-dates-alerts.json`.

## KPIs

| KPI | Definition | Source |
|---|---|---|
| Reparações por categoria / mês | `deliveredCount`, `byCategory` | [Profit of the month](pricing-payments-profit.md#profit), worked out from the WOs on the phone |
| Faturação vs. custos vs. lucro líquido | revenue · (parts cost + shipping + warranty cost + cancelled-WO losses + consumables & tools) · profit | The same, with the consumables and tools. Screen "Lucro" |
| Prejuízo de WOs canceladas | `closedCount`, `closedLossCents` per month | The same |
| Posição face à concorrência | Share of quotes 🟢 / 🟡 / 🔴 / ⚪ in the period; price-book entries without a reference or stale | WO `quoteInternal.comparison.status` · `priceBook` |
| Margem das peças | Σ (client price − cost) of parts of delivered WOs, € and % | Delivered WOs of the period |
| Lucro médio por WO | margin of delivered WOs (parts margins + labour) / delivered count (no consumables & tools) | The same |
| Valor por receber | Σ due of WOs in `ready` or `delivered` with payment ≠ paid | Query on `payment.status` (index 16) |
| Tempo médio de reparação | mean(`deliveredOn − receivedOn`) in days, per month | Delivered WOs of the month |
| WO em aberto por estado | count by status (not delivered/closed) | Query on `status` (index 13) |
| Taxa de aceitação de orçamentos | approved quotes / quotes issued (closed WOs with reason "recusou orçamento" count as refused) | WOs of the period |
| Peças na garantia do fornecedor | parts with `until ≥ today` | Parts of the last 3 years |
| Recomendações | New clients by source this month/year (site and business card included), "boca a boca" share, top referrers (clients, delivered WOs, revenue) | `clients.referral.answer` + delivered WOs ([referrals](clients-devices-gdpr.md#referrals-quem-recomendou)) |
| Reclamações ao fornecedor por resolver | claims in Pedido de exceção, RMA aberto or Enviada, oldest first, days since the last step | Parts with a claim |
| Encomendas em curso | parts Pendente de compra or Encomendada, with expected date and tracking | Parts |

## Alerts

| Alert | Condition | Default | Vector examples |
|---|---|---|---|
| `woStalled` | Status not in {ready, delivered, closed} (Aguarda Reparação included) and `today − lastStatusChangeOn ≥ stalledDays` | 14 days | Awaiting parts since 01/11 → alert on 15/11, not on 14/11 |
| `woReadyNotPicked` | Status `ready` and ≥ `readyDays` | 7 days | Ready since 10/11 → alert on 17/11. A Ready WO never gets `woStalled` too |
| `woDeliveredUnpaid` | Status `delivered` and payment ≠ paid | — | Delivered with a partial payment → alert; once fully paid → none |
| `woClosedDepositToRefund` | Status `closed` and payment `depositToRefund` | — | Closed with a 20,00 € deposit not yet refunded → alert |
| `partOrderLate` | Part `ordered` and `today > expectedOn`, or no expected date and `today − orderedOn ≥ partLateDays` | 14 days | Ordered 01/11 without expected date → alert on 15/11, not on 14/11 |
| `claimStalled` | Supplier claim not closed and no step for `claimStalledDays` | 14 days | Shipped 01/12 without result → alert on 15/12 |
| `testSessionOpen` | A test session in `open` for ≥ `testSessionOpenHours` (import its QR or cancel it with a reason) | 24 h | Opened yesterday 10:00 → alert today 10:00, not at 09:59 |

```mermaid
flowchart TD
  A(["WO saved / app start"]) --> B["AlertScheduler.evaluate wo"]
  B --> C{status}
  C -- "received … repairing" --> D["schedule woStalled at<br/>lastStatusChangeAt + stalledDays (09:00)"]
  C -- ready --> E["schedule woReadyNotPicked at<br/>lastStatusChangeAt + readyDays"]
  C -- delivered and not paid --> F["schedule woDeliveredUnpaid now + every 7 days"]
  C -- "closed / delivered paid" --> G["cancel all alerts of the WO<br/>(except deposit to refund)"]
  D & E & F --> H["notifications/main/schedule/tech-wo-{id}-{kind}<br/>(no text, for generic Web Push)"]
```

Android notifications are local and descriptive ("WO-0042 pronta há 7 dias: avisar cliente"), with an action that opens the WO. The WhatsApp shortcut uses a prefilled message, with the client's name filled in on the device only.
