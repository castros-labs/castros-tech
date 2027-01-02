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
| Reclamações ao fornecedor por resolver | claims without an answer, or with a part, money or shipping answer still to come, days since the last step | `tech/main/claims` ([rules](suppliers-and-warranty-claims.md#alerts-and-dashboard)) |
| Encomendas em curso | parts Pendente de compra or Encomendada, with expected date and tracking | Parts |

### On the Hub

The dashboard of the Hub (RF-TECH-91) shows these KPIs for a month or a year, worked out from its local copy with the rules of the app (`tech-*.json`). Every number opens the list behind it.

| Rule | Detail |
|---|---|
| Comparison | A month is compared as in ["Hoje"](#hoje); a year is not compared |
| Quotes | Count on the day the last one was sent. Acceptance is approved / sent |
| Reference shops | Shares of the quotes with parts to compare; labour alone has no position |
| Encomendas em curso | WOs with parts to buy or to arrive. The dates and the tracking are in the WO |
| Referrers | Ranking of all time, as in the app; the new clients are of the period |
| Amounts | Always visible: the Hub is not used next to clients. In a WO, costs and profit are closed in "Só para si" |
| Price book | "Desatualizados" and "Sem referência" as they are today, whatever the period. They open the list of Preços de referência with that filter |
| Not yet | Parts under the warranty of the supplier (needs the parts of every WO): with Fornecedores |

## Alerts

| Alert | Condition | Default | Vector examples |
|---|---|---|---|
| `woStalled` | Status not in {ready, delivered, closed} (Aguarda Reparação included) and `today − lastStatusChangeOn ≥ stalledDays` | 14 days | Awaiting parts since 01/11 → alert on 15/11, not on 14/11 |
| `woReadyNotPicked` | Status `ready` and ≥ `readyDays` | 7 days | Ready since 10/11 → alert on 17/11. A Ready WO never gets `woStalled` too |
| `woDeliveredUnpaid` | Status `delivered` and payment ≠ paid | — | Delivered with a partial payment → alert; once fully paid → none |
| `woClosedDepositToRefund` | Status `closed` and payment `depositToRefund` | — | Closed with a 20,00 € deposit not yet refunded → alert |
| `partOrderLate` | Part `ordered` and `today > expectedOn`, or no expected date and `today − orderedOn ≥ partLateDays` | 14 days | Ordered 01/11 without expected date → alert on 15/11, not on 14/11 |
| `claimStalled` | Supplier claim still to resolve (also a promised part or refund) and no step for `claimStalledDays` | 14 days | Shipped 01/12 without result → alert on 15/12 |
| `testSessionOpen` | A test session in `open` for ≥ `testSessionOpenHours` (import its QR or cancel it with a reason) | 24 h | Opened yesterday 10:00 → alert today 10:00, not at 09:59 |

The days of the first, second, fifth and sixth rows are in Definições → Avisos (`tech/main.alerts`, 1 to 90). The bench, "Hoje" and the notifications use the same functions. `testSessionOpen` joins with the test sessions.

## "Hoje"

- **Atenção** counts every WO that is ready, unpaid after delivery (also while back in warranty), closed with a deposit to refund, late, with parts expected today, stalled, or cancelled with parts to decide. Each line opens the bench with the same filter (`attention` of `tech-dates-alerts.json`). A WO with two subjects is in both lines. The line of the stalled claims opens Reclamações.
- **Este mês** is the [profit](pricing-payments-profit.md#profit) of the month so far against the previous month up to the same day; on the last day, or on a day that the previous month does not have, against all of it (`comparisons` of `tech-profit.json`). Without anything in the previous month there is no comparison.
- **The amounts and the name of the top referrer are hidden** every time the app opens or comes back, because the phone is used next to clients. The eye shows them. The pages Lucro and Recomendações always show theirs: the owner opened them.

## Notifications

```mermaid
flowchart TD
  A(["App start · any WO, claim or setting changes"]) --> B["AlertRules.reminders<br/>today + the next 28 days"]
  B --> C["First day of each subject,<br/>then every 7 days"]
  C --> D["At most one per WO and day:<br/>late · stalled · ready · unpaid · deposit.<br/>Claims apart, one per claim"]
  D --> E["LocalAlertScheduler (castros_core)<br/>09:00 in Lisbon"]
  E --> F["Cancels what is no longer in the list<br/>and takes solved ones off the screen"]
```

| Rule | Detail |
|---|---|
| Text | "WO-0042 pronta há 7 dias". **Never the client, the device or an amount**. A tap opens the WO, which has the WhatsApp shortcuts, or the claim |
| First day | Stalled, ready, late and claims: the day they reach the limit. Unpaid and deposit to refund: the next morning |
| Repetition | Every 7 days until it is solved (`reminders` of `tech-dates-alerts.json`). On screen, only the last one stays |
| Reach | 28 days ahead. If the app is not opened for longer, they stop until it is |
| Phones | Each phone schedules its own. What is solved on one stops on another when its app opens |
| Android | One category per subject, so each can be turned off. They come back after a restart. Signing out removes them all |
| Web Push | `notifications/main/schedule` is not written yet: it comes with the Web Push of the Hub (RF-HUB-30) |
