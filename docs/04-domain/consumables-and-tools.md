# Consumables and tools (own tab)

> Requirements: RF-TECH-23, RF-TECH-67. Collection: `tech/main/overheadExpenses` (technical name kept). In the UI this is the **"Consumíveis & Ferramentas"** tab.

**These costs have no direct impact on any WO.** A WO only has parts and labour. Consumables and tools only lower the **monthly and yearly net profit** of the hobby.

| Field | Notes |
|---|---|
| `kind` | `consumable` (glue, solder, flux, alcohol, adhesives, cleaning) or `tool` (soldering station, screwdrivers, microscope…) |
| `spentOn`, `description`, `quantity`, `totalCents` | Purchase data. The total is what was paid for everything, with shipping |
| `store` | Optional free text, with the ones already used as suggestions. It is not a supplier: glue comes from anywhere |
| `fundingKey` | Where the money came from → bridge event `ovh-{id}` (`out`) in castros-finance. Empty when it was already paid: it counts in the profit, and Finance is not told |
| `bridgeEventId` | The event that the purchase uses now: `ovh-{id}`, then `ovh-{id}n2`… after a reversal |
| `warrantyUntil` | Only for a tool, optional. Shown in the register; there is no alert |
| `gone` | Only for a tool: `{on, reason}`, with `broken`, `sold` or `lost` |
| `notes` | Optional |

## Tab features

| Feature | Behaviour |
|---|---|
| List | By month, filter by kind; month and year totals of each kind. The search looks in every month and hides the totals |
| Add / edit / delete | Writes the purchase and its bridge event in one batch. If Finance already handled the event, a server transaction writes the reversal too, and needs a connection. "Desfazer" after deleting sends the purchase as a new event |
| Invoice | Optional, up to 5 for each purchase, in `Tech/Consumiveis/{year}/` ([rules](parts-and-stock.md#invoice-of-the-supplier)). Deleting the purchase sends them to the trash, only after "Desfazer" is gone |
| Bridge event | Generic description: "Consumíveis · compra" or "Ferramentas · compra". Only a change of total, day, source or kind touches it |
| Two phones | A form saves only if the purchase is still what it was when the form opened. The fields of the purchase are written together, so the purchase and its event always agree |
| Tools register | "As minhas ferramentas": purchase date, price, notes and "Garantia até dd/MM/yyyy", useful for warranties and to know what you have |
| "Já não a tenho" | Broken, sold or lost: the tool goes to "Já não tenho" and what it cost stays. It can be taken back. The money of a sale is not recorded here: it goes in Finance, if wanted |
| Price of a tool | Counts whole in the month of the purchase, never spread over time |
| Dashboard | Shown as its own cost line in the screen "Lucro" ([profit](pricing-payments-profit.md#profit)) |

Reference results: `tech-overhead.json`.

```mermaid
flowchart LR
  C["Consumíveis & Ferramentas<br/>(own tab)"] -->|"month of spentOn"| M["Monthly profit<br/>(worked out, not stored)"]
  C -. "bridge ovh-{id} out" .-> F["castros-finance pending"]
  W["WO (parts + labour)"] -->|"revenue, parts cost"| M
  C -. "no link" .- W
```
