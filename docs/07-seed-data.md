# Seed data and labels

> Created in onboarding (`tech/main` settings and `counters/workOrders`). No real clients, brands or devices are part of the seed.

## Labels (PT-PT)

| Enum | Values → labels |
|---|---|
| `testSession.status` | `open` Aberta · `imported` Importada · `cancelledInTest` Cancelada no teste · `cancelledInTech` Cancelada na Tech |
| `testSession.cancelReason` | 1 Cliente desistiu / levou o equipamento · 2 Equipamento desligou ou ficou sem bateria · 3 A app fechou ou bloqueou · 4 Perfil, modo ou WO errado · 5 Outro (texto obrigatório) · 6 Relatório não lido (só na Tech) |
| `status` | `received` Receção · `diagnosing` Em Diagnóstico · `awaitingApproval` Aguarda Aprovação · `awaitingParts` Aguarda Peças · `awaitingRepair` Aguarda Reparação · `repairing` Em Reparação · `ready` Pronta · `delivered` Entregue · `closed` Concluída (with note "Cancelada: motivo") · `inWarranty` Em Garantia |
| `category` | `accessory` Acessório · `phone` Telemóvel · `laptop` Portátil · `desktop` Desktop · `tablet` Tablet · `smartwatch` Smartwatch · `console` Consola · `other` Outros |
| `payment.status` | `unpaid` Por pagar · `partial` Parcial / Sinal · `paid` Pago · (closed WOs) `settled` Sem valor a cobrar · `depositToRefund` Sinal por devolver |
| `closure.reason` (preset list) | Cliente recusou o orçamento · Sem reparação possível · Peça indisponível · Cliente desistiu · Outro (texto livre) |
| `part state` | `planned` Pendente de compra · `ordered` Encomendada · `received` Rececionada · `installed` Instalada · `keptInInventory` Guardada em inventário · `returnedToSupplier` Devolvida ao fornecedor · `backToStock` Devolvida ao stock |
| `partType` | `display` Ecrã · `battery` Bateria · `chargePort` Conector de carga · `backCover` Tampa traseira · `camera` Câmara · `speaker` Altifalante / auricular · `keyboard` Teclado · `fan` Ventoinha · `accessory` Acessório (não comparável) · `other` Outro |
| `comparison status` | `competitive` 🟢 · `close` 🟡 · `aboveCompetitor` 🔴 Preço acima da concorrência · `incomplete` ⚪ Sem referência completa |
| `payment kind` | `deposit` Sinal · `payment` Pagamento · `refund` Reembolso |
| `payment method` | `cash` Numerário · `mbway` MB Way · `transfer` Transferência |
| `photo kind` | `intake` Entrada/Danos · `during` Durante · `output` Saída · `supplierInvoice` Fatura do fornecedor (old photos only) |
| `supplierWarranty` | `none` Sem garantia · `d90` 90 dias · `y2` 2 anos · `y3` 3 anos |
| `quote channel` | `whatsapp` WhatsApp · `call` Chamada · `inPerson` Presencial |

## Default settings (`tech/main`)

| Setting | Default |
|---|---|
| `fundingSources` | `cash` "Numerário" · `checking` "Conta à ordem" · `cardA` "Cartão A" · `cardB` "Cartão B" (editable, keys never change once used) |
| `paymentMethodFunding` | `cash → cash` · `mbway → checking` · `transfer → checking` |
| `pricing.brackets` | 0–50 €: 10% · 50–150 €: 6% · > 150 €: 3% (marginal) |
| `pricing.minMarginCents` / `maxMarginCents` | 100 (1,00 €) / none |
| `pricing.lineRoundingStepCents` | 100 (client part prices and shipping charged rounded **up** to the euro) |
| `pricing.totalStepCents` | 500 (quote totals rounded **up** to a multiple of 5 €) |
| `pricing.defaultLaborCents` | 2000 (20,00 €) |
| `pricing.competitorBrackets` | Target on the cheapest shop's total (marginal): 0–50 €: 85% · 50–150 €: 80% · 150–300 €: 75% · > 300 €: 70% |
| `pricing.competitorCeilingGapBp` / `competitorStepCents` | 1000 (ceiling = target + 10% of the shop's total) / 500 (5 € steps) |
| `pricing.minProfitCents` | 2000 (a −5 € step never leaves less than 20,00 € profit) |
| `pricing.referenceShops` | `shopA` "Loja A" · `shopB` "Loja B" (both `includesLabor: true`). The owner types the real names in Settings; they never appear in the repo |
| `pricing.referenceStaleAfterDays` | 60 |
| `pricing.marginProfiles` | Examples to edit: "Ecrã aftermarket" 150% · "Bateria" auto · "Conector de carga" amount 5,00 € |
| `alerts.stalledDays` / `alerts.readyDays` / `alerts.testSessionOpenHours` | 14 / 7 / 24 |
| `referral.source` | `client` Cliente (escolher na lista) · `person` Outra pessoa (nome) · `socialMedia` Redes sociais · `search` Pesquisa na internet · `businessCard` Cartão de visita · `site` Site · `walkIn` Passou na rua / montra · `returning` Já era cliente · `other` Outro (texto) · `unknown` Não sabe / não indicou |
| `unlockCode.type` | `pin` PIN · `password` Palavra-passe · `pattern` Padrão |
| `warrantyClaim.status` | `exceptionRequested` Pedido de exceção · `exceptionRefused` Exceção recusada · `rmaOpen` RMA aberto · `shipped` Enviada · `confirmedReplacement` Avaria confirmada: substituição · `confirmedRefund` Avaria confirmada: reembolso · `rejected` Avaria não confirmada |
| Supplier warranty / exception warning | From the supplier (days or months), counted from `receivedOn` / after expiry a claim starts as an exception request; beyond 30 days (`claimExceptionWindowDays`) it adds "recusa provável" (never blocked) |
| Order and claim alerts | `partLateDays` 14 · `claimStalledDays` 14 |
| Carrier | Default "Correio registado"; optional tracking URL template per carrier (`{tracking}` placeholder) |
| Supplier fixtures | Fornecedor A (12 meses, limite de portes 5,00 €) · Fornecedor B (90 dias, 3,00 €) · Fornecedor C (24 meses, sem limite) · Fornecedor D (sem garantia) |
| Videos | ≤ 200 MB each, ≤ 5 per WO, upload on Wi-Fi only (setting `uploads.videosWifiOnly: true`) |
| `defaultRepairWarrantyDays` | 90 |
| `security.biometricLock` / `security.flagSecure` | false / false |
| `branding` | `{ name: "castro's tech", logoAsset: "logo-v1" }` |
| `counters/workOrders.next` | 1 (configurable in onboarding) |
| Photos per WO | 20 (constant) |

## Intake conditions

Printed on the Comprovativo de Receção. They are editable in Settings; these are the defaults.

1. O cliente é responsável pela cópia de segurança dos seus dados antes da entrega do equipamento.
2. O diagnóstico pode implicar a abertura do equipamento. Danos pré-existentes ficam registados neste comprovativo.
3. O orçamento é comunicado antes de qualquer reparação com custo e só avança com a aprovação do cliente.
4. Equipamentos não levantados no prazo de 90 dias após o aviso de "pronto" podem ser considerados abandonados.
5. Atividade de hobby sem fins comerciais. Este documento não tem valor fiscal.
6. Privacidade: o nome e o contacto são usados apenas para esta reparação e o contacto relacionado. São anonimizados ao fim de 5 anos sem atividade.

## WhatsApp and e-mail message templates

`{link}` is the tracking link, present only when the WO has its final number (S2).

| Use | Template (placeholders filled on the device) |
|---|---|
| Reception | "Olá {nome}! O {equipamento} deu entrada com o número {wo}. Pode acompanhar a reparação em {link}, com este número e o seu contacto." |
| Reply to a request | "Olá {nome}! Recebi o seu pedido de orçamento para o {equipamento}. O orçamento é gratuito. Quando lhe dá jeito trazer o equipamento?" |
| Review | "Olá {nome}! Obrigado pela confiança. Se quiser deixar a sua opinião sobre a reparação, é só abrir este link: {link de avaliação}" |
| Quote | "Olá {nome}! O orçamento para o {equipamento} é de {total} ({linhas com preço ao cliente; ofertas indicadas; portes; mão de obra}). O orçamento é gratuito. Avanço com a reparação?" |
| Ready | "Olá {nome}! O {equipamento} já está pronto ({wo}). Valor: {valor}. Quando der jeito, combinamos a entrega. {link}" |
| Reminder unpaid | "Olá {nome}, fica a faltar {valor} da reparação {wo}. Obrigado!" |
