# Consumables and tools (own tab)

> Requirements: RF-TECH-23, RF-TECH-67. Collection: `tech/main/overheadExpenses` (technical name kept). In the UI this is the **"Consumíveis & Ferramentas"** tab.

**These costs have no direct impact on any WO.** A WO only has parts and labour. Consumables and tools only lower the **monthly and yearly net profit** of the hobby.

| Field | Notes |
|---|---|
| `kind` | `consumable` (glue, solder, flux, alcohol, adhesives, cleaning) or `tool` (soldering station, screwdrivers, microscope…) |
| `spentOn`, `store`, `description`, `quantity`, `totalCents` | Purchase data |
| `fundingKey` | Where the money came from → bridge event `ovh-{id}` (`out`) in castros-finance |
| `invoice` | Optional `DriveFileRef` (folder `Tech/Consumiveis/{year}/`) |
| `notes` | Optional |

## Tab features

| Feature | Behaviour |
|---|---|
| List | By month, filter by kind, search; month and year totals |
| Add / edit / delete | Updates `monthlyStats/{spentOn month}.overheadCents` with `increment()` and the bridge event (reversal if already confirmed) |
| Tools register | Tools also appear in an "Ferramentas" list (purchase date, price, notes), useful for warranties and to know what you have |
| Totals | "Gasto em consumíveis este ano", "Gasto em ferramentas este ano" |
| Dashboard | Shown as its own cost line in "Faturação vs. Custos vs. Lucro líquido" |

```mermaid
flowchart LR
  C["Consumíveis & Ferramentas<br/>(own tab)"] -->|"overheadCents (month of spentOn)"| M["monthlyStats"]
  C -. "bridge ovh-{id} out" .-> F["castros-finance pending"]
  W["WO (parts + labour)"] -->|"revenue, parts cost"| M
  C -. "no link" .- W
```
