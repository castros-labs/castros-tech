# Screens — app and Hub Tech module

> UI in PT-PT, `pt-PT` formats, light/dark/system theme. Tech accent colour: **blue** (Hub module switcher).

## App navigation (Android)

```mermaid
flowchart TB
  subgraph nav["Bottom navigation"]
    HOJE["Hoje"]
    BEN["Bancada"]
    CLI["Clientes"]
    STK["Stock"]
    MORE["Mais"]
  end
  FAB(("＋ Nova WO")) --> NEW["Receção wizard<br/>cliente (+ quem recomendou) → equipamento (+ código guardado) → problema/danos → fotos"]
  HOJE --> FAB
  HOJE -->|"cada pendente"| BEN
  BEN --> FAB
  BEN --> WO["WO detail"]
  WO --> T1["Resumo<br/>estado · cliente · equipamento · preço"]
  WO --> T2["Diagnóstico<br/>sessões de teste · importar QR · checklist · comparar"]
  WO --> T3["Peças"]
  WO --> T4["Pagamentos"]
  WO --> T5["Fotos (≤ 20)"]
  WO --> T6["Documentos<br/>receção · resumo"]
  WO --> T7["Histórico de estados"]
  CLI --> CD["Ficha do cliente<br/>WhatsApp · chamada · equipamentos · WOs · recomendado por · recomendações · agradecimentos"]
  STK --> SI["Artigo · movimentos · entrada de lote"]
  MORE --> CON["Consumíveis &<br/>Ferramentas"]
  CON --> CT["Lista por mês · totais · registo de ferramentas"]
  WO --> T0["Orçamento<br/>custos · margens (interno) · ofertas · concorrência · total múltiplo de 5 € · enviar"]
  MORE --> DASH["Dashboard do hobby"]
  MORE --> FOR["Fornecedores"]
  MORE --> REC["Reclamações"]
  T3 --> REC
  MORE --> SCN["Ler QR (atalho global)"]
  MORE --> SET["Definições<br/>origens de dinheiro · métodos · alertas · garantia · condições · segurança · contador"]
  MORE --> PB["Preços de referência<br/>Loja A · Loja B · histórico"]
```

Five destinations: six do not fit on a phone with a large font. The app opens on Hoje. For now the WO detail is one page with sections (Fotografias and Documentos included) and not tabs.

## Screen inventory (app)

| Screen | Main content | Requirements |
|---|---|---|
| **Hoje** (first screen) | Atenção (**pedidos de orçamento do site**, prontas por levantar, por pagar, sinais por devolver, encomendas atrasadas, peças previstas para hoje, reclamações paradas, sessões de teste abertas, WOs paradas; "Nada pendente" when empty), Bancada summary (Aguarda Reparação highlighted), Este mês vs. mês anterior, Recomendações, Atalhos. The eye shows the amounts, hidden on every opening; "Personalizar Hoje" hides and reorders the cards ([castros-hub 08-daily-dashboards](https://github.com/castros-labs/castros-hub/blob/main/docs/08-daily-dashboards.md)) | RF-TECH-90, 92 |
| Pedido do site | Name, contact, device, problem, handover, how they found the owner; Responder · Converter em WO (opens Receção filled in) · Apagar | RF-TECH-92, 93 |
| Bancada | **One list with a title per status**, only those that have repairs, with **Aguarda Reparação** highlighted (columns do not fit on a phone; the Hub has them). Em curso / Entregues / Concluídas, search by number, client or device in all of them, filter by category, **Por receber** (with the total missing), **Encomendas atrasadas**, **Peças por decidir**, **Reembolsos por receber** or any other line of the Atenção of Hoje, which opens the bench with its filter. A cancelled WO shows its loss, "＋ Nova WO". Badges: stalled, ready N days, unpaid, photos pending, parts late, open supplier claim | RF-TECH-09…11, 53…55, 82, 85 |
| Receção (wizard) | Client search/create (duplicate warning, **"Quem recomendou os seus serviços?"** for a new client), device pick/create, **unlock code** (stored code with "Ainda é este?" Sim / Alterar / Remover, or new: PIN / palavra-passe / padrão on a 3 × 3 grid, "Sem código"), problem, damage, reception date, warranty toggle and days, At most 4 steps, then the page "WO-0042 criada" with "Adicionar fotografias" and the Comprovativo de Receção, both optional, and "Concluir"; from a client or a device it skips those already answered. Nothing is saved before the last one, and leaving asks first. "Possível garantia" offers to open the WO that still covers the device | RF-TECH-01…08, 35, 74, 87 |
| WO · Resumo | Device card with **"Código: •••••• · Mostrar / Ocultar"** (no copy; "Alterar", "Apagar"), status with its next step as a button and "Mudar estado" for the others (skip, step back with a reason, cancel), "Desfazer" after each change, "Avisar cliente" when ready, "Reabrir" when concluded, "Eliminar reparação" in the menu while in Receção, quote with its dates, "Cliente aprovou" / "Cliente recusou" ("Repor o aprovado"), "Novo orçamento", labour, total, comparison chip, payment status, due, internal profit (negative on a cancelled WO, with the calculation); "Enviar link de acompanhamento"; on a delivered WO, "Pedir avaliação" | RF-TECH-13…15, 24…28, 70, 74…77, 95, 96 |
| Concluir como cancelada | Dialog with the reason, then the page "Destino das peças": per bought part "Guardar em inventário" / "Devolver ao fornecedor", "Guardar todas" / "Devolver todas", "Decidir depois"; one return per supplier ("Enviar à parte" splits it) with return shipping, source of the money, tracking and expected refund; live loss `peças + portes + portes de devolução − reembolsos`; deposit refund prompt | RF-TECH-13, 70 |
| WO · Orçamento | Lines with where the part comes from ("Por comprar", "Do stock" with what there is, "Já a tenho"), model, part type and base cost → client price in whole euros (auto margin or manual %, €, exact price, profile), "Oferta" checkbox with host line, inline prompt for missing or stale shop prices, labour input (20 € default), shipping, total (multiple of 5 €) with the competitor adjustment explained and the comparison chip 🟢/🟡/🔴/⚪. **Internal panel** "Só para si" (cost, margin €/%, profit, Loja A / Loja B totals, why the total was adjusted), closed by default. Draft kept on leaving. "Rever e enviar" shows a preview with client prices only, then WhatsApp, "Disse por chamada" or "Disse pessoalmente" | RF-TECH-12, 24, 62…66, 68, 69 |
| WO · Diagnóstico | **Sessões de teste** (timeline #1, #2… with phase, state Aberta / Importada / Cancelada no teste / Cancelada na Tech, failures or reason), "Nova sessão de teste" (QR + typed code), "Importar relatório", "Cancelar sessão" (reason required), "Correr checklist", versions per phase, pre/post comparison | RF-TECH-40…50, 72, 73 |
| WO · Peças | List with **order state** chips (Pendente de compra · Encomendada · Rececionada · Instalada), supplier, tracking link, expected date, supplier warranty ("até dd/MM" from reception), "Seguir encomenda" or "Copiar tracking", bridge status, "Chegou" (date and end of the warranty); menu: Encomendar or Registar compra, Faturas ("Com 1 fatura" on the part), Corrigir compra, Anular, Afinal não chegou, Tirar da reparação; "Encomendar peças" for all that is missing; "Adicionar peça" outside the quote. A part can come from the stock ("Usar do stock") and go back ("Devolver ao stock"). On a cancelled WO: "Decidir peças", "Voltar a decidir", and the returns with "Recebido", "Não vai haver reembolso", "Corrigir devolução" and "Anular devolução". Later: shipping-only lines. "Reclamar ao fornecedor" in the menu, and "Reclamação · RMA aberto" on a part that has one | RF-TECH-16…21, 79, 81…84 |
| Encomendar peças | Parts to include, "Já a tenho comigo", supplier (or "Novo fornecedor"), warranty, real cost of each part, shipping, where the money came from ("Já estava paga: não avisar"), dates, order reference, tracking and "Juntar fatura" | RF-TECH-16, 18, 19, 31…33 |
| Faturas | Of a part or a lot, on a page of its own; of a consumable or tool, in its form. Each one with when it was added, whether it was sent and how many parts it is of: "Ver", "Partilhar", "Remover". "Juntar outra fatura": "Tirar fotografia" (the camera opens again until going back) or "Escolher ficheiro" | RF-TECH-19 |
| Reclamar ao fornecedor | Part, WO and supplier, warning when out of warranty, "O que tem a peça", videos ("Gravar vídeo" or gallery; "Guardar" blocked without one). For a part from the stock, the supplier and the day it was bought | RF-TECH-79, 80, 83 |
| Reclamação | The next step highlighted (Aceite / Recusada, Registar RMA, Peça enviada, Registar resposta, reembolso dos portes, Peça chegou, Recebido), then the RMA, shipment with proof, answer, refunds with their bridge status, videos with their upload state, and "Só para si" with the cost. Menu: "Corrigir descrição", "Voltar um passo atrás", "Eliminar reclamação" | RF-TECH-79, 80, 83, 84 |
| Reclamações (Mais) | "Por resolver" first, longest without a step on top, then "Resolvidas"; state, days since the last step and cost | RF-TECH-86 |
| Fornecedores (Mais) | List with the warranty, open claims and how many were accepted, archived ones apart; form with warranty, shipping refund limit, site, contact, carrier and notes; "Arquivar" / "Repor" | RF-TECH-81 |
| Entregar (dialog) | Final price (multiple of 5 €, typed by hand until the quote exists) and date, with the end of the warranty; when delivered again, "Foi substituída alguma peça?" Não / Sim | RF-TECH-09, 14, 15 |
| Garantia (dialog) | On "Em Garantia": "É necessário o código de desbloqueio para verificar a anomalia?" Sim (show or ask) / Não. Out of time, it asks to accept first | RF-TECH-15, 78 |
| WO · Pagamentos | State (Por pagar, Sinal recebido, Pago em parte, Pago, Sinal por devolver, Sem valor a cobrar), "Falta receber", the movements with their bridge status ("Finance: por confirmar / confirmado / ignorado"; tap to correct or annul), "Registar sinal / pagamento / reembolso" and "Lembrar pagamento". **"Só para si"** (closed) with the profit after the delivery. The dialog has kind, amount (filled with what is missing), method and date; it opens by itself after a delivery with money missing and after cancelling with money received | RF-TECH-25…28, 31…33, 55 |
| Origens de dinheiro (from Definições) | Names of the sources and which one each method goes to; a used one can be renamed, not removed | RF-TECH-32 |
| WO · Fotografias | "Fotografias · 2 de 20" with the thumbnails and what still has to be sent. "Adicionar fotografias": kind (suggested by the status), "Tirar fotografias" or "Escolher da galeria". Tap one: zoom, change the kind, delete. | RF-TECH-34 |
| WO · Documentos | Comprovativo de Receção and Resumo de Reparação, each with its version and whether it was sent: "Ver", "Partilhar", or "Desatualizado" with "Criar versão 2". Without what it needs, it says what is missing. After a delivery the app offers the summary. "Incluir diagnóstico" comes in R3 | RF-TECH-35…39 |
| Scanner | Camera, multi-part progress "2/3", preview → WO and phase → confirm | RF-TECH-42…47 |
| Clientes | Search, list with last WO, client page with history, **"Recomendado por"** (Alterar, with history), "Recomendações: n", "Registar agradecimento"; "Eliminar cliente" in the menu | RF-TECH-01…05, 87…89 |
| Equipamento | Category, client, SN/IMEI, notes, unlock code ("••••••" · Mostrar · Alterar · Apagar); "Eliminar equipamento" in the menu | RF-TECH-04, 74…77 |
| Stock | Items with quantity, average cost and value, search, "Stock baixo" and "Arquivados". "Entrada" (quantity, total paid with shipping, date, supplier, source of the money, invoice). Item page: movements (the invoices are in the menu of the lot), "Acertar quantidade" with a reason, low-stock limit, "Anular entrada", "Recalcular", archive, units "já contabilizadas" from cancelled WOs | RF-TECH-20…22, 71 |
| Preços de referência | Price book: list by model and part type, last cost and client price, Loja A / Loja B prices with dates, filters (sem referência, desatualizados, acima da concorrência), entry detail with editable shop prices and comparable toggle (history chart and merge: Hub) | RF-TECH-68 |
| Consumíveis & Ferramentas | In "Mais". Tab "Gastos": month with arrows, filter, search in every month, totals of the month and year. Tab "As minhas ferramentas": price, notes, warranty, "Já não tenho". Form with kind, description, quantity, total paid, source of the money ("Já estava paga: não avisar"), date, shop with suggestions, warranty (tools), notes and invoices; "Já não a tenho" / "Afinal ainda a tenho"; "Eliminar" in the menu, with "Desfazer" | RF-TECH-23, 67 |
| Ficheiros por enviar | From the line of the Atenção of Hoje. Each photo, PDF, invoice or video that was not sent, with the reason, "Repetir" and "Descartar"; "Autorizar" when the Drive needs it | RF-TECH-19, 38 |
| Documentos (Definições) | Phone and site on top of the PDFs, conditions of the intake receipt (one per paragraph, at most 10), "Repor o texto original" | RF-TECH-35, 36 |
| Lucro | In "Mais": month or year with arrows. Profit, revenue and each cost line, deliveries by category, average per repair, and every WO that counts with its amount (tap to open). The year has a line per month | RF-TECH-29, 30, 51, 52 |
| Recomendações | From its card on Hoje or "Mais". Ranking (referred clients, delivered WOs, revenue, profit; tap for the client), clients by source, "boca a boca" | RF-TECH-89 |
| Avisos | In Definições. Days for "pronta", "parada", "encomenda atrasada" and "reclamação parada" (1 to 90), permission of this phone, shortcut to the categories of Android | RF-TECH-53…55, 85, 86 |
| Dashboard | KPIs of [dashboards-alerts](04-domain/dashboards-alerts.md#kpis) | RF-TECH-51…52 |
| Definições | Orçamentos (default labour, 20 € profit floor, reference shops, stale days, margin profiles; brackets, cap, rounding steps, competitor target and ceiling gap: Hub), funding sources, method mapping, alert thresholds, default warranty, documents (contact and conditions), biometric, `FLAG_SECURE`, number of the first WO (only while no WO has one); vídeos só em Wi-Fi (of this phone, on by default) | RF-TECH-24, 32, 59, 60, 62, 63, 65, 69, 80 |

## Hub — Tech module

> **State (R2):** Bancada, WO, Clientes, Equipamento, Reclamações, Preços de referência and Dashboard exist. The Hub creates, edits and deletes **WOs, clients and devices**, makes and sends its **quote**, and changes its **state** and its **payments**. It also corrects and merges the **reference prices**; the rest is read only and is changed in the app. QR, PDFs and the other pages come in later slices.
>
> **Only with a connection:** the server confirms each change at once, all or nothing. If another device changed the WO after the owner saw it, nothing is written and the Hub says so. When editing, only the fields that the owner changed are written, and only a change of those same fields is refused, with "Ver como ficou". Without a connection the buttons are off.

| Page | Hub-specific capabilities |
|---|---|
| Bancada | Columns by status or a dense table (the browser remembers), tabs Em curso, Entregues and Concluídas, search, filters by status, category, client, payment and alert. The filters stay in the address; the text of the search does not, because it can be a name. On a phone or a tablet, one list by status, as in the app. **Dragging a card** to another column changes the state, with the conditions of [wo-lifecycle](04-domain/wo-lifecycle.md): the columns where it cannot go fade, and "Entregue" and "Cancelada" appear as two more targets. When nothing is missing it changes at once, with "Desfazer"; otherwise a dialog asks first. Every card, row and list item also has "Mudar estado", for touch and keyboard |
| Nova reparação | One page, from Bancada, a client, a device or `W`; what is already known comes filled in. Client (search, or a new one with the duplicate warning and "Quem recomendou?"), device (one of the client or a new one, with "Possível garantia" and a link to that WO), unlock code, problem, day and warranty. Nothing is written until "Criar reparação", which is one transaction and gives the final number; leaving before asks first. The first WO of all says that it will be `WO-0001` and where to choose another number |
| WO | One page with everything: status and history, client, device, quote, parts, payments, files, claims, warranty. A button with the usual next step and "Mudar estado" with all of them; "Cliente aprovou" and "Cliente recusou"; "Decidir destino" of the parts of a cancelled WO; payments to register, correct and annul, offered on delivery and when a cancelled WO has a deposit. "Editar" for the texts, the day, the warranty and the final price once delivered; the unlock code to add, change or delete; "Eliminar reparação" only in Receção, and in the app when it has photos or PDFs. Orders of parts, photos and the PDFs stay in the app. Costs and profit closed in "Só para si". Photos and PDFs open in the Drive; one that was not sent shows "por enviar, no telemóvel". Later: QR import via **webcam or uploaded image**. PDF generation with `@react-pdf` |
| Orçamento | The quote window (RF-TECH-12), from the WO, or by choosing "Aguarda Aprovação" when there is no quote yet. Parts on the left, each one opening in place; on the right, always up to date, what the client sees, the warnings and "Só para si", closed. On a phone the total goes below the parts. A part that is not complete does not count, and stops "Rever e enviar" and "Guardar rascunho". "Rever e enviar" shows only the view of the client. By WhatsApp, the quote is saved first and "Abrir WhatsApp" opens the message, which the owner sends. The draft is the one of the app, but it is only kept with **"Guardar rascunho"**: leaving with changes asks first. If the state, the quote or the draft changed on another device meanwhile, nothing is written, with "Ver como ficou" |
| Clientes, Equipamento | Search by name or phone, history, recommendations, "Possível garantia". Edit, delete (only without repairs), "Alterar quem recomendou" and "Registar agradecimento". A pattern is drawn with the mouse or a finger, or dot by dot with the keyboard. The unlock code hides again when the page or the window is left, and is never printed. Later: **"Rever clientes inativos"** → GDPR anonymisation (Hub only) |
| Recomendações | In the dashboard: ranking of referrers (referred clients, delivered WOs, revenue, profit), new clients of the period by source and "boca a boca". Later: rewards given and CSV export (RF-TECH-89) |
| Fornecedores | List with **warranty** (e.g. "12 meses", "90 dias", "Sem garantia"), shipping refund limit, default carrier, parts bought, open claims, claim success rate; create/edit/deactivate (RF-TECH-81) |
| Reclamações | All supplier claims with status, RMA number, tracking, days since the last step, net warranty cost (RF-TECH-86) |
| Stock, Consumíveis & Ferramentas | Bulk entry, CSV export |
| Preços de referência | Same as the app, plus filters by part type and category, "Atualizar preços" for several parts in the list, history chart, merge and CSV export ([rules](04-domain/price-references.md#the-preços-screen)). Cards on a phone. The filters stay in the address, the text of the search does not. Leaving with prices to save asks first |
| Dashboard | Month or year: the KPIs of [dashboards-alerts](04-domain/dashboards-alerts.md#on-the-hub), charts of 12 months with a table, drill-down to the WOs and to each amount (RF-TECH-91) |
| Definições | Same as the app, plus the margin and competitor brackets |

Keyboard shortcuts: `W` new WO, `/` search, `G B` bancada, `G D` dashboard.
