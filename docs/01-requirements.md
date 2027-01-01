# Requisitos — castro's tech (`US-TECH` / `RF-TECH`)

> Âmbito: a app Android **castro's tech** e o **módulo Tech do castro's hub**. Um requisito sem indicação aplica-se aos dois. Os RNF globais (`RNF-01…32`) e os requisitos transversais (`RF-HUB`) estão no [castros-hub](https://github.com/castros-labs/castros-hub/tree/main/docs/01-requirements). Os requisitos da app de testes e do catálogo estão no [castros-test](https://github.com/castros-labs/castros-test/tree/main/docs).
>
> **Prioridade:** `M` Must · `S` Should · `C` Could. As regras detalhadas estão em [04-domain](04-domain/).
>
> **IDs estáveis:** um requisito nunca muda de número. Os requisitos novos recebem o próximo número livre (RF-TECH-62 em diante) e ficam no épico a que pertencem.

## Resumo por épico

| Épico | US | RF | Release |
|---|---|---|---|
| E1 — Clientes, equipamentos e recomendações | US-TECH-01…02, 29 | RF-TECH-01…05, 87…89 | R2 |
| E2 — Ciclo de vida da WO, orçamento e garantias | US-TECH-03…07, 26…28 | RF-TECH-06…15, 62…66, 68…70, 74…80, 83, 84, 86 | R2 |
| E3 — Peças, encomendas, fornecedores, stock, consumíveis e ferramentas | US-TECH-08…10 | RF-TECH-16…23, 67, 71, 81, 82, 85 | R2 (stock: R5) |
| E4 — Preço, pagamentos e lucro | US-TECH-11…13 | RF-TECH-24…30 | R2 |
| E5 — Ponte com a castros-finance (produtor) | US-TECH-14 | RF-TECH-31…33 | R2 |
| E6 — Fotos e documentos | US-TECH-15…17 | RF-TECH-34…39 | R2 |
| E7 — Diagnósticos (sessões de teste, QR e checklists) | US-TECH-18…21 | RF-TECH-40…50, 72, 73 | R3 |
| E8 — Dashboards e alertas | US-TECH-22…23, 30 | RF-TECH-51…55, 90, 91 | R2 (completo: R5) |
| E9 — RGPD | US-TECH-24 | RF-TECH-56…58 | R5 |
| E10 — Segurança da app | US-TECH-25 | RF-TECH-59…61 | R2 |
| E11 — Site público | US-TECH-31…33 | RF-TECH-92…97 | S2 |

---

## E1 — Clientes e equipamentos

### US-TECH-01 — Registar um cliente em segundos · `M` · R2

**Como** dono, **quero** registar ou encontrar um cliente rapidamente na receção **para** não criar duplicados nem fazer o cliente esperar.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-01** | **Cliente**: nome (obrigatório), telefone (E.164, opcional), email (opcional), notas. **Sem NIF.** | • O telefone aceita "912 345 678" e guarda "+351912345678".<br>• Um número de outro país precisa do indicativo ("+34 600 000 001"). Um que não se percebe é recusado, com explicação.<br>• Passa `phone-numbers.json`.<br>• **Eliminar** só com rede e só um cliente que nunca teve WO nem recomendou ninguém; leva os equipamentos dele. Fica no registo de alterações, sem nomes. |
| **RF-TECH-02** | **Pesquisa normalizada** (sem acentos nem maiúsculas) por nome ou telefone. Aviso de **possível duplicado** ao criar (mesmo `nameNormalized` ou mesmo telefone). | • "joao" encontra "João". Criar um "Joao" com o mesmo telefone mostra "Já existe: João", com "Abrir" (na receção, "Usar este") e "Criar na mesma". |
| **RF-TECH-03** | Atalhos de **WhatsApp** (`wa.me/<número>`) e **chamada** (`tel:`) na ficha do cliente e na WO. | • Sem telefone, os atalhos não aparecem. |

### US-TECH-02 — Equipamentos reutilizáveis com histórico · `M` · R2

**Como** dono, **quero** associar cada WO a um equipamento do cliente **para** ver o histórico de reparações do mesmo aparelho.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-04** | **Equipamento**: cliente, categoria (`Acessório`, `Telemóvel`, `Portátil`, `Desktop`, `Tablet`, `Smartwatch`, `Consola`, `Outros`), marca, modelo, SN/IMEI (opcional), notas. | • A categoria define o perfil de testes ou a checklist sugerida (E7).<br>• A categoria é obrigatória, e também a marca ou o modelo.<br>• Fica sempre no mesmo cliente. **Eliminar** só com rede e só um equipamento que nunca teve WO. |
| **RF-TECH-05** | **Histórico** do equipamento e do cliente: lista de WOs (estado, datas, valor, resolução). | • Um equipamento com uma WO entregue e ainda dentro da garantia mostra "Possível garantia: WO-0042", com a data em que acaba. |

### US-TECH-29 — Saber quem me recomenda · `S` · R2

**Como** dono, **quero** registar quem recomendou cada cliente novo **para** ter estatísticas de como os clientes chegam e, no futuro, retribuir a quem me angaria mais clientes.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-87** | Ao criar um cliente, a app pergunta **"Quem recomendou os seus serviços?"**: um cliente existente (pesquisa), outra pessoa (nome), redes sociais, pesquisa na internet, cartão de visita, site, passou na rua/montra, já era cliente, outro (texto) ou "Não sabe". Pode saltar-se. | • Escolher um cliente aumenta as recomendações desse cliente.<br>• Um cliente não pode recomendar-se a si próprio. |
| **RF-TECH-88** | **Alterar mais tarde** na ficha do cliente ("Recomendado por → Alterar"), quando o cliente se lembra depois: a recomendação passa do recomendador antigo para o novo e a alteração fica no histórico. As recomendações são **contadas a partir das respostas dos clientes**, nunca guardadas num contador, que dois aparelhos podiam deixar errado. | • Passa `reattribution` em `tech-referrals.json`. |
| **RF-TECH-89** | **Estatísticas e agradecimentos**: ranking dos recomendadores (clientes recomendados, WOs entregues, faturação e lucro dessas WOs), percentagem de clientes por "boca a boca" e por origem; na ficha, "Recomendações: n" e "Registar agradecimento" (data + o que foi dado). | • Passa `expected` em `tech-referrals.json` (Cliente A: 2 clientes, 3 WOs, 260,00 €; boca a boca 83,3%). |

## E2 — Ciclo de vida da WO

### US-TECH-03 — Abrir uma WO na receção, mesmo sem rede · `M` · R2

**Como** dono, **quero** criar a WO na bancada sem rede **para** registar logo o problema, os danos e as fotos de entrada.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-06** | **Nova WO**: cliente + equipamento (existentes ou novos no mesmo ecrã), data de receção (hoje), problema reportado, danos visíveis, garantia da reparação (ligada, 90 dias por defeito). Estado inicial `Receção`. | • Criar cliente, equipamento e WO num só fluxo de ≤ 4 ecrãs; no Hub, numa só página.<br>• Nada fica gravado até ao último passo.<br>• O cliente e o equipamento de uma WO não mudam. Uma WO criada por engano **elimina-se** só em `Receção` e com rede (com fotografias ou PDFs, só na app); fica no registo de alterações, sem dados do cliente, e o número não volta a ser usado. |
| **RF-TECH-07** | **Numeração**: offline → `WO-TMP-XXXX`; quando há rede → `WO-0001…` por transação Firestore ([fluxo](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-wo-numbering.md)). Na app, todas as WO começam com o número provisório, mesmo com rede, e recebem o definitivo em segundos. No Hub, que só grava com rede, nascem já com o definitivo. O número da primeira escolhe-se nas Definições, enquanto nenhuma tiver número. | • Nunca há dois números iguais, mesmo com vários aparelhos ao mesmo tempo.<br>• O número definitivo nunca muda. |
| **RF-TECH-08** | **Fotos de entrada** (tipo `Entrada/Danos`) logo na receção. Ficam na fila até haver número definitivo e rede (RF-HUB-18). | • A WO mostra "3 fotos por enviar" enquanto estiver offline. |

### US-TECH-04 — Avançar a WO pelos estados · `M` · R2

**Como** dono, **quero** mudar o estado da WO com 1 toque, podendo saltar etapas **para** acompanhar a bancada sem burocracia.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-09** | **Máquina de estados** (8 principais + 2 laterais, incluindo **Aguarda Reparação**) com as transições e as condições de [wo-lifecycle.md](04-domain/wo-lifecycle.md). Pode avançar-se para qualquer estado principal seguinte (saltar etapas) e recuar um estado com motivo. | • `Entregue` exige valor final definido.<br>• `Pronta` exige a resolução preenchida.<br>• Cada mudança tem "Desfazer".<br>• Passa `tech-work-orders.json`. |
| **RF-TECH-10** | Cada mudança acrescenta `{estado, data, nota}` a `statusHistory` (máximo de 50), atualiza `lastStatusChangeAt` e reagenda os alertas. | • O histórico mostra a duração de cada estado. |
| **RF-TECH-11** | **Bancada** (app e Hub): no Hub, vista Kanban por estado e lista; **na app, uma só lista com um título por estado** e só os estados com reparações. Filtros: estado, categoria, cliente, pagamento. | • Arrastar um cartão no Hub muda o estado (com as mesmas condições): logo, com "Desfazer", quando não falta nada; se faltar um dado, pergunta antes de gravar.<br>• O mesmo faz-se sem arrastar, com "Mudar estado" em cada cartão (toque e teclado).<br>• O Hub só muda estados com ligação e recusa a mudança se a reparação mudou entretanto noutro aparelho. |

### US-TECH-05 — Emitir o orçamento com margem garantida · `M` · R2

**Como** dono, **quero** lançar o orçamento com o preço base das peças e deixar a app calcular o valor a apresentar ao cliente **para** garantir margem em cada peça sem perder competitividade.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-12** | **Janela de emissão de orçamento**: linhas de peças com descrição, modelo, tipo de peça, quantidade e **custo base**; a app calcula o **preço ao cliente** de cada linha pela regra de margem (RF-TECH-62), em euros inteiros; mão de obra (RF-TECH-24); portes arredondados ao euro; total múltiplo de 5 € com ajuste face à concorrência (RF-TECH-69). Painel **interno** com custo, margem em € e %, lucro e totais das lojas de referência. "Enviar" guarda um snapshot do orçamento (`sentOn`, canal: WhatsApp / chamada / presencial), atualiza a base de preços (RF-TECH-68), muda o estado para `Aguarda Aprovação` e prepara uma mensagem de WhatsApp **só com preços ao cliente**. A aprovação regista `approvedOn` e as linhas passam a peças da WO (`planned`), com o preço ao cliente congelado. Cada linha diz de onde vem a peça: **Por comprar**, **Do stock** ou **Já a tenho**; uma peça do stock só sai dele com a aprovação. Um orçamento a meio fica guardado como **rascunho** na WO. Até a reparação estar `Pronta`, pode emitir-se um **novo orçamento** a partir do anterior: se já havia um aprovado, pede o motivo, a WO volta a `Aguarda Aprovação` e, se o cliente recusar, pode repor-se o aprovado. **Orçamentos gratuitos.** | • Passa 100% de `quotes` em `tech-pricing.json` (ecrã 38,50 € + película oferecida 2,50 € → ecrã 46 €, total **70 €**, mão de obra 24 €).<br>• Novo orçamento de 145 € recusado → volta aos 70 € aprovados e ao estado anterior.<br>• A mensagem e o PDF nunca contêm custos, margens nem preços das lojas de referência. |
| **RF-TECH-62** | **Regra de margem automática** por peça: escalões **marginais degressivos** (10% nos primeiros 50 €, 6% entre 50 € e 150 €, 3% acima), margem mínima de 1,00 €, teto opcional e arredondamento do preço ao cliente **para cima ao euro** (sem cêntimos). Escalões, taxas, mínimo, teto e arredondamento são configuráveis (os escalões, só no Hub). Ver [pricing](04-domain/pricing-payments-profit.md#margin-algorithm-degressive-marginal-brackets). | • 100,00 € → 108 € (8%); 250,00 € → 264 € (5,6%); 38,50 € → 43 €; 5,00 € → 6 €.<br>• Sem saltos: uma peça mais cara nunca fica com preço ao cliente mais baixo (verificado de 0 a 600 €). |
| **RF-TECH-63** | **Margem manual por linha**: percentagem (ex.: 150% num ecrã aftermarket), valor fixo em € ou preço final exato (em euros inteiros). **Perfis de margem** reutilizáveis nas definições; a base de preços sugere a última margem usada para a mesma peça. | • Ecrã de 20,00 € a 150% → 50 €.<br>• Peça trazida pelo cliente (custo 0 €) → a app propõe o preço exato de 0 €.<br>• Um preço exato com cêntimos é recusado. |
| **RF-TECH-64** | **Oferta**: checkbox por linha. O cliente vê "Oferta · 0 €"; o custo da oferta é somado à base da **linha anfitriã** (por defeito a peça mais cara; escolha manual possível), à qual se aplica a regra de margem. Sem linha anfitriã, a oferta é real e o custo reduz o lucro. As ofertas ficam fora da comparação com a concorrência. | • Película de 2,50 € oferecida com um ecrã de 38,50 € → ecrã a 46 €. |
| **RF-TECH-65** | **Comparação com as lojas de referência pelo total final**: os preços das lojas incluem mão de obra, por isso compara-se o **total do orçamento** com a soma dos serviços equivalentes na loja mais barata que tenha preço para todas as linhas comparáveis. Estado: 🟢 até ao teto (RF-TECH-69) · 🟡 entre o teto e 100% · 🔴 **"Preço acima da concorrência"** (> 100%) · ⚪ "Sem referência completa". Ver [pricing](04-domain/pricing-payments-profit.md#totals-multiples-of-5--and-the-competitor-adjustment). | • Conector de carga: total 30 € contra 29,99 € na Loja B → alerta vermelho.<br>• Ecrã + bateria: só a Loja A tem as duas → compara com 178,99 €.<br>• Peças acessórias (adesivo) não entram na soma. |
| **RF-TECH-66** | **Visibilidade**: custos, margens, lucro e preços das lojas de referência só aparecem nas vistas internas (app Tech e Hub). PDFs, mensagens de WhatsApp e qualquer exportação para o cliente usam apenas preços ao cliente. | • O modelo `wo-document` não tem campos de custo, margem ou concorrência.<br>• Um teste verifica que o texto do PDF não contém custos. |
| **RF-TECH-69** | **Total múltiplo de 5 € e ajuste à concorrência por escalões**: `T0` = (peças + portes cobrados + mão de obra) arredondado **para cima a 5 €**. O **alvo** é calculado sobre o total da loja mais barata com **escalões marginais degressivos** (85% dos primeiros 50 €, 80% de 50 € a 150 €, 75% de 150 € a 300 €, 70% acima): quanto mais cara a reparação, menor a percentagem. **Teto** = alvo + 10% do total da loja. Abaixo do alvo → **sobe de 5 € em 5 €** até o atingir (nunca acima do teto); entre alvo e teto → mantém; acima do teto → **−5 €** uma vez, se o lucro da WO continuar ≥ 20 €. Escalões, teto e lucro mínimo configuráveis. A diferença vai para a mão de obra mostrada ao cliente. | • Loja a 79,90 € → alvo 66,42 € (83,1%); a 178,99 € → 144,24 € (80,6%); a 500 € → 375 € (75%).<br>• Ecrã + bateria: 90 € → **145 €** (alvo 144,24 €).<br>• Bateria: 60 € → 70 € (alvo 65,70 €, teto 73,60 €).<br>• Botão de volume: 25 € abaixo do alvo de 25,50 €, mas 30 € passaria o teto de 28,50 € → mantém 25 €.<br>• Conector de carga: −5 deixaria 18 € de lucro → mantém 30 €.<br>• O alvo em € nunca desce quando o preço da loja sobe (verificado de 0 a 1 000 €). |

### US-TECH-26 — Base de preços de referência alimentada pelos orçamentos · `M` · R2

**Como** dono, **quero** que todas as peças usadas em orçamentos fiquem numa base de dados com os preços das lojas que uso como referência **para** comparar cada orçamento sem voltar a pesquisar e acompanhar a evolução dos preços.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-68** | **Base de preços** (`priceBook`): cada linha de orçamento cria ou atualiza uma entrada por peça (categoria + modelo + tipo de peça; nos acessórios e em "Outro", a descrição em vez do tipo) com o último custo, o último preço ao cliente, a última margem, as reparações orçamentadas e o **preço do serviço em cada loja de referência** (data da observação). Se faltar um preço ou tiver mais de 60 dias, a janela do orçamento pede-o (opcional). Histórico de observações. Só no Hub: o gráfico, juntar duas peças, mudar os preços de várias de uma vez e exportar para CSV. Lojas configuráveis (nomes reais só nos dados do dono; nos documentos: Loja A, Loja B). Ver [price-references.md](04-domain/price-references.md). | • Um orçamento offline atualiza a base na sincronização.<br>• Uma peça nova cria a entrada; a segunda vez propõe os preços guardados.<br>• Um preço com mais de 60 dias aparece como "desatualizado".<br>• Duas peças juntadas ficam com o preço mais recente de cada loja e o histórico das duas. |

### US-TECH-06 — Concluir uma WO cancelada · `M` · R2

**Como** dono, **quero** concluir uma WO sem reparação, com o motivo registado **para** manter o histórico certo (os orçamentos são gratuitos, por isso nunca há cobrança).

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-13** | Uma WO cancelada passa ao estado **`Concluída`** com a observação **"Cancelada" + motivo** (lista: cliente recusou o orçamento, sem reparação possível, peça indisponível, cliente desistiu, outro + texto). Disponível a partir de qualquer estado antes de `Entregue`. **Nunca há taxa.** O destino das peças segue RF-TECH-70 e pode ficar para depois. Se existir sinal, a app propõe o reembolso. "Reabrir" volta ao estado anterior e reverte o prejuízo: as peças guardadas voltam à WO se ainda estiverem no stock, as que voltaram ao stock saem outra vez, e as devolvidas continuam devolvidas, com os portes e o reembolso como custo da WO. | • Uma WO concluída por cancelamento não gera receita (`tech-profit.json`).<br>• Um sinal não devolvido gera o alerta "Sinal por devolver". |
| **RF-TECH-70** | **Peças de uma WO cancelada**: as peças vindas do stock voltam ao stock. Para **cada peça comprada para a WO** a app pergunta: **"Guardar em inventário"** ou **"Devolver ao fornecedor"** ("Guardar todas" e "Devolver todas" disponíveis). **"Decidir depois"** deixa a WO marcada "Peças por decidir", e o prejuízo conta-as até lá; serve também para WOs canceladas antes de existir a pergunta. Uma peça **a caminho** pode ser anulada, devolvida ou guardada, e neste caso só entra no stock quando chega. Na devolução, pede os **portes de devolução** de cada envio (um por fornecedor por defeito, pode haver mais) e o **reembolso previsto** (por defeito o custo das peças). O previsto conta logo no prejuízo; **"Recebido"** regista o valor real e só aí a Finance é avisada, e **"Não vai haver reembolso"** retira-o. A WO fica com **lucro negativo** e mostra o cálculo: `peças + portes + portes de devolução − reembolsos`. A mão de obra nunca conta. | • Inventário: ecrã 38,50 € + portes 6,17 € → **−44,67 €** (o adesivo que já era de stock não conta).<br>• Devolução, mesmo fornecedor: 62,16 + 6,17 + 4,50 − 62,16 → **−10,67 €**.<br>• Dois fornecedores: dois envios de devolução → −18,56 € (`tech-pricing.json`, `cancellation`).<br>• Passa 100% de `tech-cancelled-parts.json`.<br>• A Bancada filtra "Peças por decidir" e "Reembolsos por receber". |

### US-TECH-07 — Garantia da reparação e reabertura · `M` · R2

**Como** dono, **quero** dar garantia às reparações e reabrir a WO dentro do prazo **para** tratar reclamações sem criar uma WO nova.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-14** | Garantia da reparação **ativa por defeito, 90 dias** (configurável por WO). `until = deliveredOn + dias`. Numa nova entrega depois de `Em Garantia`, a app pergunta **"Foi substituída alguma peça?"**: Não mantém a data; Sim recomeça os mesmos dias a contar dessa entrega. | • Entregue a 20/11/2026 com 90 dias → garantia até **18/02/2027** (`tech-dates-alerts.json`).<br>• Entregue outra vez a 15/01/2027: sem peça substituída continua até 18/02/2027; com peça, até 15/04/2027 (`tech-work-orders.json`). |
| **RF-TECH-15** | `Em Garantia`: só a partir de `Entregue` e dentro do prazo (fora do prazo, exige confirmação). Daí segue para `Pronta` → `Entregue`. Os custos novos (peças, portes) contam como **custo de garantia** no mês da nova entrega e **não há cobrança** por defeito. | • A WO mostra "Garantia: 1 reabertura". |

### US-TECH-27 — Guardar o código de desbloqueio do equipamento · `S` · R2

**Como** dono, **quero** registar o PIN, a palavra-passe ou o padrão do equipamento e tê-lo à mão na próxima intervenção, escondido até eu pedir, **para** testar o equipamento sem voltar a pedir o código ao cliente.

> Âmbito de hobby ([ADR-0010](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0010-device-unlock-code-hobby-scope.md)): sem encriptação própria nem apagamento automático. Se a atividade passar a empresa, deixa de se guardar o código.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-74** | **Código de desbloqueio** na receção (Nova WO) e no cartão do equipamento da WO: tipo (PIN, palavra-passe, padrão desenhado numa grelha 3 × 3) e o código. Opcional ("Sem código"). O recibo de entrada diz "Código de desbloqueio fornecido: Sim/Não", nunca o código. | • Funciona offline.<br>• O PDF não contém o código (teste). |
| **RF-TECH-75** | Guardado **no equipamento** (`devices/{id}.unlockCode`), não na WO, para ser reutilizado: numa nova WO do mesmo equipamento, a receção mostra logo **"Código 482915 · Ainda é este?"** (Sim / Alterar / Remover); se for um **padrão**, mostra a **imagem do desenho** na grelha 3 × 3 em vez do texto. **Sem apagamento automático.** | • Uma segunda WO do mesmo equipamento propõe o código guardado, visível.<br>• Um padrão aparece desenhado (pontos numerados, início marcado). |
| **RF-TECH-76** | **Mostrar**: o código aparece como "••••••" até um toque em "Mostrar"; "Ocultar" ou sair do ecrã volta a escondê-lo. Sem botão de copiar nem seleção de texto. Igual no Hub. | • Ao voltar ao cartão depois de sair, o código está escondido. |
| **RF-TECH-77** | **Nunca sai da ficha**: não aparece em PDFs, mensagens, notificações, exportações, pesquisa nem registos de erros. "Apagar código" a qualquer momento; a anonimização RGPD apaga-o. | • A exportação CSV de equipamentos não tem a coluna do código. |

### US-TECH-28 — Processos de garantia bem documentados · `M` · R2

**Como** dono, **quero** que cada garantia confirme se preciso do código para verificar a anomalia e que as reclamações ao fornecedor tenham sempre o vídeo da anomalia anexado **para** conseguir reproduzir o problema e provar o defeito ao fornecedor.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-78** | Ao passar uma WO a **Em Garantia**, ou ao abrir uma WO para um equipamento com "Possível garantia", a app pergunta **"É necessário o código de desbloqueio para verificar a anomalia?"**. Sim → mostra logo o código guardado (texto ou desenho do padrão) com "Ainda é este?", ou pede-o; Não → regista a resposta no histórico da WO. | • Gherkin GAR-01, GAR-02. |
| **RF-TECH-79** | **Reclamação ao fornecedor (RMA)** numa peça: descrição da anomalia e **vídeo da anomalia obrigatório** (o mesmo enviado ao fornecedor); **número de RMA** e data de abertura; **envio**: data, transportadora (por defeito "Correio registado"), **número de tracking**, custo dos portes, comprovativo opcional; **resultado**: avaria confirmada com substituição ou reembolso, ou avaria não confirmada, mesmo sem envio. Quando a **substituição chega**, a app pergunta "Usar nesta reparação" ou "Guardar no stock"; entra a custo 0 e não muda o estado da WO nem o preço. Também se reclama uma **peça do stock**, escolhendo o fornecedor e, se souber, o dia da compra. Ver [suppliers-and-warranty-claims.md](04-domain/suppliers-and-warranty-claims.md). | • Guardar sem vídeo está bloqueado com "Anexe o vídeo enviado ao fornecedor".<br>• Com uma reclamação, a compra não se anula nem a peça se devolve por outro caminho.<br>• Pode voltar-se um passo atrás; só se elimina sem dinheiro nem substituição.<br>• Passa `claims`, `claimEvents` e `claimStats` em `tech-warranty.json`. |
| **RF-TECH-80** | **Vídeos da avaria**, nas reclamações: gravados com a câmara do telemóvel ou escolhidos da galeria, até **200 MB** cada e **5 por WO**, sem compressão e **sem localização**, enviados para `Tech/WO/{woNumber}/` com upload resumível e, por defeito, **só em Wi-Fi** (escolha de cada telemóvel, em Definições). Ficam na fila offline como as fotos, e podem ser partilhados com o fornecedor antes de seguirem. Não contam para o limite de 20 fotos e nunca entram nos PDFs. | • Um vídeo de 150 MB gravado sem rede é enviado quando houver Wi-Fi.<br>• O 6.º vídeo, um com mais de 200 MB ou um que não se consiga ler são recusados com uma mensagem clara. |
| **RF-TECH-83** | **Exceção, nunca bloqueio**: com a garantia expirada (ou sem garantia registada), a reclamação começa como **Exceção pedida** (pendente da decisão do fornecedor) → Exceção aceite (segue o RMA) ou Exceção recusada (fecha). Até 30 dias depois do fim mostra "Garantia expirada há N dias"; depois de 30 dias acrescenta "recusa provável", mas **deixa sempre criar**. | • Expirada há 22 dias → Exceção pedida.<br>• Expirada há 35 dias → Exceção pedida com o aviso "recusa provável" (vetor `warrantyEligibility`). |
| **RF-TECH-84** | **Reembolso dos portes**: só depois de o resultado do RMA confirmar a avaria, a app pergunta "O fornecedor reembolsa os portes?"; propõe o mínimo entre os portes pagos e o limite do fornecedor. Os portes pagos, o reembolso da peça e o dos portes geram movimentos na ponte e contam como custo (ou recuperação) de garantia no dia em que o dinheiro se move: um reembolso prometido só conta em **"Recebido"**. | • Portes 4,50 € com limite 3,00 € → reembolso 3,00 €.<br>• Avaria não confirmada → a pergunta não aparece. |
| **RF-TECH-86** | **Acompanhamento**: Mais → **Reclamações**, com as por resolver primeiro (exceção pedida, RMA aberto, peça enviada, ou com a peça, o dinheiro ou a resposta dos portes em falta), os dias desde o último passo e o custo. Alerta `claimStalled` sem passos há 14 dias (configurável), no Hoje e às 09:00, repetido de 7 em 7 dias. | • Uma reclamação enviada há 15 dias sem resultado gera o alerta.<br>• Um reembolso prometido há 14 dias também.<br>• Tocar no aviso abre a reclamação. |

## E3 — Peças, stock, consumíveis e ferramentas

### US-TECH-08 — Registar as peças de cada WO · `M` · R2

**Como** dono, **quero** registar cada peça com o preço, os portes, o estado da encomenda e a garantia do fornecedor **para** saber o custo real, acompanhar as encomendas e reclamar peças defeituosas.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-16** | **Peça**: origem (compra ou stock), **fornecedor** (lista de fornecedores), descrição, tipo de peça, ligação à base de preços, quantidade, **custo base unitário**, portes, origem do dinheiro (`fundingKey`), fatura (RF-TECH-19), **margem interna** e **preço ao cliente** congelado na aprovação. **Estado da encomenda**: `Pendente de compra` → `Encomendada` (data, referência da encomenda, tracking opcional, data prevista opcional) → `Rececionada` (data de receção) → `Instalada`; numa WO cancelada: `Guardada em inventário`, `Devolvida ao fornecedor` ou `Devolvida ao stock`. Uma peça por comprar pode passar a vir do stock, e uma peça do stock que não foi usada pode voltar para lá. | • **Encomendar** pede o fornecedor, a data, o custo real de cada peça, os portes e a origem do dinheiro. "Já a tenho comigo" receciona logo; "Já estava paga" não avisa a Finance.<br>• **Instalada** fica sozinha quando a WO passa a `Pronta` ou é entregue, com "Desfazer".<br>• Uma compra pode ser corrigida ou anulada em qualquer estado.<br>• **Peça fora do orçamento**: é um custo do dono e não muda o preço ao cliente.<br>• Passa 100% de `tech-part-orders.json`.<br>• `partsCostCents` e `shippingCostCents` da WO são sempre a soma das suas peças.<br>• Se o custo real diferir do orçado, o preço ao cliente mantém-se e a margem absorve a diferença. |
| **RF-TECH-17** | **Linhas só de portes ou de custos de devolução** (preço 0, portes > 0). | • Contam como portes no PDF e no lucro. |
| **RF-TECH-18** | **Garantia do fornecedor** a contar da **data de receção** da peça, com o prazo do fornecedor (dias ou meses, editável na peça), e estado "Em garantia até dd/MM/yyyy". Antes de rececionada não há garantia. | • Fornecedor B (90 dias), rececionada a 31/10/2025 → até 29/01/2026 (vetor `tech-warranty.json`).<br>• 24 meses a partir de 29/02/2024 → 28/02/2026. |
| **RF-TECH-19** | **Fatura do fornecedor**, opcional, ligada ao que foi comprado: peças de uma WO, um lote de stock ou um consumível ou ferramenta. Junta-se ao registar a compra ou mais tarde, com a câmara (várias páginas num só PDF) ou de um ficheiro (PDF ou imagem). Vai para o Drive pela fila: `Tech/WO/{woNumber}/`, `Tech/Stock/{ano}/` ou `Tech/Consumiveis/{ano}/`. **Ver**, **Partilhar** e **Remover**. | • Uma fatura pode ser de várias peças. Ao juntá-la mais tarde, a app propõe as da mesma compra (fornecedor, dia e número de encomenda).<br>• Até 5 por compra, até 10 páginas fotografadas e 5 MB cada uma.<br>• O papel fica num PDF legível e sem localização; um PDF escolhido não é alterado.<br>• Sem rede ou com número provisório, espera no telemóvel.<br>• Remover, ou anular a compra, manda-a para o lixo do Drive (30 dias), a não ser que seja também de outra peça comprada. A de um gasto eliminado só vai depois de passar o "Desfazer".<br>• Corrigir uma compra não mexe na fatura. A app não lê os valores dela.<br>• Nunca aparece nos PDFs do cliente nem vai para a Finance.<br>• Passa 100% de `tech-documents.json`. |
| **RF-TECH-81** | **Fornecedores** (app → Mais → Fornecedores, com adição rápida ao encomendar; depois também no Hub): nome, site, contacto, **garantia por defeito** (dias ou meses, ou sem garantia), **limite de reembolso dos portes de devolução**, transportadora por defeito, notas, ativo. A lista mostra a garantia, as reclamações abertas e quantas foram aceites; no Hub, também as peças compradas. | • Não há dois fornecedores com o mesmo nome. Um arquivado sai das escolhas e pode ser reposto.<br>• Escolher um fornecedor numa peça preenche a garantia por defeito. |
| **RF-TECH-82** | **A WO segue as peças**: ao aprovar o orçamento, a WO vai para **Aguarda Peças** se houver peças pendentes de compra ou encomendadas, senão para **Aguarda Reparação**; quando a última peça é rececionada, passa sozinha de Aguarda Peças para **Aguarda Reparação** (com registo no histórico). | • Uma peça que ficou de fora de um orçamento novo não segura a WO; uma adicionada fora do orçamento segura, se a WO ainda estiver em Aguarda Peças.<br>• Se dois telemóveis sem rede receberem cada um a sua última peça, a WO fica em Aguarda Peças e a ficha propõe o passo seguinte.<br>• Passa 100% de `woStatusFromParts` em `tech-warranty.json`. |
| **RF-TECH-85** | **Alerta `partOrderLate`**: peça encomendada depois da data prevista, ou, sem data prevista, 14 dias depois da encomenda (configurável). | • Na Bancada, a WO mostra "encomenda atrasada", com o filtro "Encomendas atrasadas". Notificação às 09:00 e prazo em Definições → Avisos.<br>• Passa `partAlerts` em `tech-dates-alerts.json`. |

### US-TECH-09 — Stock simples para peças compradas em lote · `S` · R5

**Como** dono, **quero** dar entrada de peças compradas em lote e consumi-las nas WOs **para** imputar o custo certo a cada reparação.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-20** | **Entrada de lote**: artigo novo ou existente, quantidade, **total pago com portes**, data, fornecedor e origem do dinheiro (gera um evento na ponte; "Já estava paga" não avisa a Finance). A app calcula o custo de cada unidade e o custo médio ponderado. Há **um artigo por tipo de peça e modelo**, com a chave da base de preços. Uma entrada não se edita: **"Anular entrada"** retira-a, com rede, recalcula o custo médio e cria um estorno se a Finance já a tratou. A fatura é opcional (RF-TECH-19). | • 10 un. por 6,50 € → 0,65 € cada.<br>• 10 un. a 0,53 €, sai 1, e depois 5 un. a 0,80 € → custo médio de 0,63 €.<br>• Passa 100% de `tech-stock.json`. |
| **RF-TECH-21** | **Consumo numa WO** (peça com origem "stock"): abate com `increment(−q)` e copia o **custo médio** para a peça. Sai quando o cliente aprova o orçamento, ou logo que é adicionada fora dele. Volta ao stock, ao custo com que saiu, se a aprovação for retirada, se um novo orçamento não a tiver, ou com "Devolver ao stock". | • Funciona offline. Se o stock ficar negativo, aparece um aviso (não bloqueia).<br>• O ID de cada movimento vem da peça: a mesma saída feita em dois telemóveis só conta uma vez, e a segunda é recusada inteira.<br>• Os movimentos só se criam; uma gravação repetida é recusada e não conta a dobrar. |
| **RF-TECH-22** | Lista de stock com a quantidade, o custo médio, o valor em stock, pesquisa e um alerta de **stock baixo** (limite opcional por artigo). Ficha do artigo com os movimentos, **"Acertar quantidade"** (quebra, contagem) com motivo, arquivar e **"Recalcular"**, que soma tudo outra vez a partir dos movimentos. | • Um ajuste não altera o custo médio.<br>• Abrir a Bancada não lê o stock. |
| **RF-TECH-71** | **Peças guardadas de WOs canceladas**: entram no stock com as unidades **já contabilizadas** (`expensedUnits`: o custo já está no prejuízo da WO cancelada). Contam no custo médio (base do preço ao cliente), mas são consumidas primeiro e com **custo 0** no lucro da WO seguinte, que mostra "Custo já contabilizado na WO-xxxx". O destino pode mudar enquanto a peça não for usada noutra WO. | • Passa o segundo caso de `tech-stock.json` (teclado guardado: a WO seguinte conta 0, a outra conta 12,00 €). |

### US-TECH-10 — Gerir consumíveis e ferramentas · `M` · R2

**Como** dono, **quero** uma aba própria para consumíveis (colas, estanho, fluxo) e ferramentas **para** controlar esses gastos sem os misturar nas WOs.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-23** | **Aba "Consumíveis & Ferramentas"**: registo com tipo (consumível / ferramenta), data, loja (texto livre, com sugestões das já usadas), descrição, quantidade, total pago, origem do dinheiro (gera um evento na ponte; "Já estava paga" não gera) e fatura opcional (RF-TECH-19). **Sem impacto direto nas WOs**: conta apenas no lucro líquido do mês da despesa. Ver [consumables-and-tools.md](04-domain/consumables-and-tools.md). | • Nenhuma WO mostra ou soma estes valores.<br>• Aparecem como linha de custo própria no ecrã "Lucro" e no dashboard.<br>• O preço de uma ferramenta conta todo no mês da compra.<br>• Passa 100% de `tech-overhead.json`. |
| **RF-TECH-67** | **Gestão** na aba: lista por mês com filtros por tipo, pesquisa em todos os meses, totais do mês e do ano, e um registo de ferramentas (data de compra, preço, notas, garantia opcional). "Já não a tenho" (avariada, vendida ou perdida) tira a ferramenta da lista sem mexer no gasto. | • Editar ou apagar muda logo os totais e o lucro e, se o evento da ponte já estiver confirmado, gera um estorno.<br>• "Já não a tenho" pode ser desfeito e nunca avisa a Finance. |

## E4 — Preço, pagamentos e lucro

### US-TECH-11 — Mão de obra ajustável e total coerente · `M` · R2

**Como** dono, **quero** uma mão de obra pré-definida que posso ajustar ao serviço **para** que o total e o PDF saiam sempre discriminados e certos.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-24** | **Mão de obra 20,00 € por defeito** (configurável), editável por WO para serviços mais ou menos delicados. A mão de obra mostrada ao cliente = total − peças − portes cobrados, por isso absorve o arredondamento a 5 € e o ajuste à concorrência (RF-TECH-69). Se o dono escrever um total à mão (**múltiplo de 5 €**, sem ajuste automático), a mão de obra é recalculada, com avisos "Mão de obra negativa", "Lucro abaixo de 20 €" e "Preço acima da concorrência" quando aplicável. | • Total escrito de 80 € no orçamento ecrã + película → mão de obra 34 € e alerta "Preço acima da concorrência" (`tech-pricing.json`).<br>• Um total de 82 € é recusado. |

### US-TECH-12 — Sinal, pagamentos e reembolsos · `M` · R2

**Como** dono, **quero** registar o sinal e os pagamentos com o método **para** saber o que falta receber.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-25** | **Pagamento**: tipo (`Sinal`, `Pagamento`, `Reembolso`), valor, método (`Numerário`, `MB Way`, `Transferência`), data. A origem/destino do dinheiro (`fundingKey`) vem do método (configurável). | • Um sinal pode ser registado antes de haver valor final.<br>• Ao entregar com dinheiro em falta, a app abre o registo do pagamento, que pode ficar para depois.<br>• Um pagamento acima do valor em falta é aceite, com aviso.<br>• **Anular** em vez de apagar: o movimento fica riscado na lista e deixa de contar.<br>• Uma WO com movimentos por anular não pode ser eliminada. |
| **RF-TECH-26** | **Estado do pagamento**: `Por pagar` · `Parcial / Sinal` · `Pago`; numa WO concluída por cancelamento: `Sem valor a cobrar` ou `Sinal por devolver`. Regras de `paymentStatus` em `tech-pricing.json`. **Valor em dívida** = total − pago. | • Total 70 €, sinal 20 € + 30 € → Parcial, faltam 20 €.<br>• Calculado sempre a partir dos movimentos da WO, nunca de um total guardado. |
| **RF-TECH-27** | **Reembolso** (ex.: devolução do sinal numa WO concluída por cancelamento) reduz o pago e gera um evento `out` na ponte. | • Sinal de 20,00 € reembolsado → "Sem valor a cobrar" e o alerta desaparece.<br>• Ao cancelar uma WO com dinheiro recebido, a app propõe o reembolso.<br>• Nunca se devolve mais do que o cliente pagou. |

### US-TECH-13 — Lucro real do hobby · `M` · R2

**Como** dono, **quero** ver o lucro por WO e por mês **para** saber se o hobby compensa.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-28** | **Lucro por WO** (interno) = total − custo das peças (incluindo ofertas; unidades já contabilizadas a 0) − portes (e, se a WO foi reaberta, os portes de devolução menos os reembolsos) = margens das peças + mão de obra. Numa WO cancelada: − prejuízo (RF-TECH-70). Mostrado na WO a partir de `Entregue` ou `Concluída`. | • Usa o custo real das peças compradas.<br>• As WOs não entregues mostram "lucro previsto" (a partir do orçamento). |
| **RF-TECH-29** | **Lucro mensal e anual** contado pela **data de entrega**: receitas − custo das peças − portes − custos de garantia − prejuízos de WOs canceladas (no mês da conclusão) − consumíveis e ferramentas. Ecrã "Lucro", por mês e por ano, com as reparações que entram nas contas. | • Passa 100% de `tech-profit.json` (março de 2026: 106,87 €; abril de 2026: 14,06 €).<br>• Uma WO entregue conta no mês da entrega, mesmo por pagar.<br>• O que se comprou num regresso em garantia conta no mês da nova entrega.<br>• Uma WO cancelada com peças por decidir conta o custo todo, com aviso de que pode mudar. |
| **RF-TECH-30** | Os **totais do mês não são guardados**: calculam-se na hora a partir das WOs e dos gastos que o telemóvel já tem. Cada WO guarda à parte os custos de garantia (`warrantyCost`). | • Entregar, desfazer, corrigir a data, cancelar, reabrir ou corrigir um gasto muda logo o mês certo.<br>• O lucro de uma WO e o do mês nunca discordam. |

## E5 — Ponte com a castros-finance (produtor)

### US-TECH-14 — Avisar a Finance quando uso dinheiro pessoal · `M` · R2

**Como** dono, **quero** que os recebimentos e as compras do hobby gerem pendentes na castros-finance **para** os saldos pessoais baterem certo sem escrever duas vezes.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-31** | Gera eventos `bridge/main/events` com ID determinístico para: pagamentos/sinais/reembolsos de WO, peças compradas, portes de devolução e reembolsos de fornecedores numa WO cancelada (`wo-{id}-ret-{n}` / `wo-{id}-rfd-{n}`), lotes de stock e consumíveis/ferramentas (`ovh-{gasto}`) (RF-HUB-19). A descrição é genérica (`"WO-0042 · pagamento"`), sem nomes de clientes. | • Cada peça comprada é um evento, criado ao encomendar. Os portes seguem na primeira peça da compra.<br>• O reembolso de um fornecedor só gera o evento quando é marcado como **recebido**, com o valor real.<br>• Um lote gera `stk-{movimento}`; uma peça guardada ou tirada do stock não gera nada, porque o dinheiro já saiu.<br>• Repetir a gravação offline não duplica eventos.<br>• Dois telemóveis sem rede nunca escolhem o mesmo ID. |
| **RF-TECH-32** | **Origens de dinheiro** (`fundingSources`) configuráveis nas definições da Tech (ex.: `cash` "Numerário", `checking` "Conta à ordem", `cardA` "Cartão A"), e um mapa **método de pagamento → origem** (Numerário → `cash`; MB Way e Transferência → `checking`). | • A Tech nunca lê contas da Finance; só conhece as chaves.<br>• Uma origem já usada pode mudar de nome, mas não pode ser removida. |
| **RF-TECH-33** | Alterar ou anular um movimento cujo evento já foi **confirmado** gera um **estorno** (`-rev-k`) e, se for o caso, um novo evento (RF-HUB-21). Movimentos com evento `pending` reescrevem o mesmo evento. | • Mudar só o tipo de `Sinal` para `Pagamento` não mexe na ponte.<br>• Anular com o evento `pending` muda-o para `dismissed`.<br>• Vale também para lotes, portes de devolução, reembolsos de fornecedores, e consumíveis e ferramentas.<br>• O estorno precisa de rede. Se a Finance confirmou enquanto o telemóvel estava sem rede, a correção é recusada inteira e a app explica. |

## E6 — Fotos e documentos

### US-TECH-15 — Fotos organizadas por WO · `M` · R2

**Como** dono, **quero** tirar fotos por tipo **para** documentar o estado do equipamento à entrada e à saída.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-34** | Tipos: `Entrada/Danos`, `Durante`, `Saída`. A fatura do fornecedor liga-se à compra (RF-TECH-19); as fotos antigas com esse tipo continuam visíveis. **Máximo de 20 por WO.** Compressão no dispositivo (1600 px, JPEG 80, sem GPS) e fila de envio para `Tech/WO/{woNumber}/`. | • A 21.ª foto é recusada com uma mensagem clara.<br>• A galeria mostra as miniaturas locais enquanto as fotos não estão enviadas.<br>• Tiradas com a câmara do telemóvel, que volta a abrir até carregar em voltar, ou várias da galeria. Na receção são opcionais.<br>• Se o Android fechar a app com a câmara aberta, a foto não se perde.<br>• Mudar o tipo não envia a foto outra vez. Apagar manda-a para o lixo do Drive (30 dias). |

### US-TECH-16 — Comprovativo de Receção · `S` · R2

**Como** dono, **quero** entregar ao cliente um comprovativo na receção **para** deixar claro o problema reportado, os danos e as condições.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-35** | PDF **Comprovativo de Receção** (opcional): logótipo, número da WO (provisório se offline), data, cliente, equipamento, problema reportado, danos visíveis, **condições** (responsabilidade da cópia de segurança, prazo de levantamento, aviso de privacidade) e o rodapé "Documento informativo sem valor fiscal". | • Gerado offline em < 2 s.<br>• Válido contra `wo-document.schema.json` (`intakeReceipt`).<br>• Diz se foi fornecido um código de desbloqueio, **nunca o código**.<br>• O telefone e o site do cabeçalho e as condições escrevem-se em Definições → Documentos. Vazios, não aparecem. |

### US-TECH-17 — Resumo de Reparação / Comprovativo de Serviço · `M` · R2

**Como** dono, **quero** gerar o resumo da reparação com os custos discriminados **para** o partilhar com o cliente e guardar uma cópia.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-36** | PDF **Resumo de Reparação**: cabeçalho (logótipo, data de emissão, `woNumber`), equipamento (marca, modelo, SN se aplicável) e cliente/contacto, problema e resolução, **peças ao preço ao cliente** (descrição, quantidade, preço unitário; ofertas como "Oferta · 0,00 €"), **portes**, **mão de obra**, subtotal, total, pago e em dívida, garantia da reparação, e o rodapé **"Documento informativo sem valor fiscal — não serve de fatura"**. | • Total = subtotal + mão de obra (validado em `contracts/tools/validate.py`).<br>• A partir de `Pronta`, com o preço final e a resolução escritos. Uma WO cancelada não tem resumo.<br>• Um total abaixo do preço das peças mostra a diferença como "Desconto".<br>• Nunca contém custos, margens, lucro nem o código de desbloqueio. |
| **RF-TECH-37** | Checkbox **"Incluir diagnóstico"**: tabela compacta do último diagnóstico ou da **comparação pré/pós**. | • Desligada por defeito. |
| **RF-TECH-38** | **Partilhar** (folha de partilha do Android: WhatsApp, email, impressão) e **cópia automática** para `Tech/WO/{woNumber}/` no Drive (pela fila). | • Uma WO provisória partilha, mas só copia para o Drive depois do número definitivo. O mesmo vale para as fotos.<br>• Partilhar outra vez sem mudanças não cria uma versão nova.<br>• O que não seguiu aparece no "Hoje", com "Repetir" e "Descartar".<br>• Eliminar uma WO manda as fotos e os PDFs dela para o lixo do Drive. |
| **RF-TECH-39** | **Versões**: cada geração cria `documents/{id}` com uma versão incremental. Alterar dados da WO depois de gerar mostra "PDF desatualizado". O PDF provisório é regenerado com o número definitivo. | • Nome do ficheiro: `WO-0042_resumo_v2.pdf`.<br>• Só desatualiza o que o PDF diz da reparação. Mudar o contacto ou as condições nas Definições não desatualiza os que já existem.<br>• Passa 100% de `tech-documents.json`. |

## E7 — Diagnósticos (QR e checklists)

### US-TECH-18 — Sessões de teste da WO · `M` · R3

**Como** dono, **quero** que cada teste feito com a Castro's Test (ou o `/check`) fique registado numa sessão de teste da WO, mesmo os que falham ou são cancelados, **para** ter o histórico completo do diagnóstico de cada reparação. Uma WO pode ter várias sessões (pré, pós, re-testes).

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-40** | **"Nova sessão de teste"** cria `testSessions/{token}` com um **token opaco** (12 caracteres, uso único), `woId`, número da sessão na WO (`#1`, `#2`…), **fase** (pré ou pós, sugerida pelo estado da WO) e estado `open`. Se a WO já tiver uma sessão aberta, a app oferece "Mostrar sessão aberta #n" ou "Nova sessão". O token não expira enquanto a sessão estiver aberta. | • O token não contém o número da WO nem dados pessoais.<br>• Uma WO com 3 sessões mostra #1, #2, #3. |
| **RF-TECH-41** | Mostra o QR `CTP1:{token}` em ecrã inteiro, com o brilho no máximo, e o **código escrito** por baixo em grupos de 4 (`k3J9-xQ2m-Lp_A`) para equipamentos com a câmara avariada. | • Funciona offline (a sessão sincroniza depois). |
| **RF-TECH-72** | **Histórico de sessões** na WO (separador Diagnóstico): cada sessão com número, fase, estado (**Aberta** · **Importada** · **Cancelada no teste** · **Cancelada na Tech**), datas, resumo (falhas) ou motivo de cancelamento. As checklists manuais também criam uma sessão (já importada). Nenhuma sessão é apagada. | • Uma sessão cancelada continua visível com o motivo.<br>• Uma sessão importada liga ao diagnóstico correspondente. |
| **RF-TECH-73** | **Cancelar uma sessão aberta na Tech** (quando não há QR para ler): motivo obrigatório da mesma lista da Castro's Test mais "Relatório não lido", texto até 60 caracteres (obrigatório em "Outro"). Fica no histórico e na auditoria. Sessões abertas há mais de 24 h geram o alerta `testSessionOpen`. | • Cancelar sem motivo é impossível.<br>• Uma sessão aberta desde ontem às 10:00 gera o alerta hoje às 10:00. |

### US-TECH-19 — Importar o relatório da Castro's Test · `M` · R3

**Como** dono, **quero** ler o QR do relatório com a câmara **para** anexar o diagnóstico à WO sem escrever nada.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-42** | Leitor de QR (câmara) com suporte para **multi-parte** ("2/3 lidos"), mantendo as partes até 10 min. | • Um relatório de 1 QR é importado em < 3 s (RNF-06). |
| **RF-TECH-43** | **Descodificação e validação** segundo o [contrato CT1](https://github.com/castros-labs/castros-hub/blob/main/contracts/README.md#the-ct1-qr-envelope): cabeçalho, CRC32, limite de 4 KB, JSON Schema, índices dentro do catálogo `cv`, notas como texto simples. | • Gherkin QR-03…07. |
| **RF-TECH-44** | **Associação à WO e à sessão** sempre pelo token (`pt` é obrigatório no relatório). Token de uma sessão já fechada → aviso; se não for o mesmo QR, a app propõe anexar como **nova sessão** da mesma WO. Token desconhecido (sessão criada noutro equipamento ainda por sincronizar) → a app sincroniza e, se continuar desconhecido, pede a WO e cria a sessão marcada "associada manualmente". | • Gherkin QR-01, QR-02, QR-16. |
| **RF-TECH-45** | **Fase** (pré ou pós): herdada da sessão de teste. **Relatório de cancelamento** (bloco `x`): guardado como diagnóstico com `outcome: cancelled` e o motivo, a sessão passa a "Cancelada no teste"; nunca fica ativo nem entra na comparação pré/pós. | • A fase pode ser alterada antes de confirmar.<br>• Gherkin QR-13. |
| **RF-TECH-46** | **Versões**: um novo diagnóstico da mesma fase **não substitui** o anterior; o mais recente fica ativo (`activeDiagnostics.{fase}`). | • O histórico de diagnósticos mostra todas as versões. |
| **RF-TECH-47** | **Duplicados**: o mesmo QR (`sha256(rawQr)`) importado duas vezes na mesma WO é detetado ("já importado"). | • Não cria uma segunda versão. |

### US-TECH-20 — Comparar antes e depois · `M` · R3

**Como** dono, **quero** ver o que melhorou e o que piorou entre o diagnóstico pré e o pós **para** confirmar a reparação e mostrar ao cliente.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-48** | **Comparação pré/pós** por código de teste: **melhorou** (Falhou → Passou, verde), **piorou** (Passou → Falhou, vermelho), mantém-se OK, mantém-se com falha, novo no pós, em falta no pós, outros. Resumo por classe. | • Passa 100% de `tech-comparison.json` (2 melhorias, 1 regressão). |

### US-TECH-21 — Checklists manuais para consolas e outros · `M` · R3

**Como** dono, **quero** correr checklists manuais na Tech para equipamentos onde a Castro's Test não corre **para** ter o mesmo registo de diagnóstico.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-49** | As checklists vêm do **catálogo publicado** (testes com a plataforma `tech`, perfis `CONSOLE`, `DESKTOP`, `SMARTWATCH`, `OTHER`), lido do Firestore com cache offline. | • Fonte única de verdade com o módulo Test do Hub. |
| **RF-TECH-50** | Cada passo é marcado Passou / Falhou / Não aplicável, com nota opcional. O resultado é guardado como um diagnóstico (`source: checklist`) com fase, versão e comparação, tal como os QR. | • Entra na comparação pré/pós e no PDF. |

## E8 — Dashboards e alertas

### US-TECH-22 — Dashboard do hobby · `M` · R2/R5

**Como** dono, **quero** um dashboard da Tech **para** acompanhar o volume, a faturação e o lucro.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-51** | Indicadores: reparações por categoria e por mês; **faturação vs. custos vs. lucro líquido**; **lucro médio por WO**; **valor por receber** (WOs Pronta/Entregue com dívida); tempo médio de reparação (entrega − receção); WOs em aberto por estado; peças ainda na garantia do fornecedor. | • O lucro médio usa só as WOs entregues no mês (março de 2026: 40,60 €). |
| **RF-TECH-52** | Fonte: as WOs e os gastos que a app já tem no telemóvel (só lê o que mudou), sem totais guardados. | • Mudar de mês ou de ano não lê nada do servidor. |

### US-TECH-23 — Alertas da bancada · `M` · R2

**Como** dono, **quero** ser avisado de WOs paradas, prontas por levantar e entregues por pagar **para** não deixar nada esquecido.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-53** | **WO parada**: estado diferente de Pronta/Entregue/Concluída sem alterações há **≥ 14 dias** (configurável). | • Parada desde 01/11 → alerta a 15/11, não a 14/11 (`tech-dates-alerts.json`).<br>• O prazo (1 a 90 dias) muda-se em Definições → Avisos e vale na Bancada, no Hoje e nas notificações. |
| **RF-TECH-54** | **Pronta por levantar** há **≥ 7 dias** (configurável). Atalho "Avisar cliente por WhatsApp". | • Uma WO Pronta não gera também o alerta de parada. |
| **RF-TECH-55** | **Entregue por pagar** (estado do pagamento diferente de Pago). Notificações locais (Android), às 09:00: **uma por reparação e por dia, só com o número da WO**, repetida de 7 em 7 dias até resolver. Também para sinais por devolver, paradas, prontas por levantar e encomendas atrasadas. `notifications/main/schedule`, para o Web Push genérico (RF-HUB-30), chega com o Web Push. | • Desaparece quando o pagamento fica completo.<br>• "Lembrar pagamento" abre o WhatsApp só com o que falta. |

### US-TECH-30 — Abrir a app e ver logo o que tenho para fazer hoje · `M` · R2

**Como** dono, **quero** que a app abra num ecrã "Hoje" com os pendentes e os números do mês **para** organizar o dia na bancada sem procurar em listas ([castros-hub 08-daily-dashboards](https://github.com/castros-labs/castros-hub/blob/main/docs/08-daily-dashboards.md)).

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-90** | **Ecrã "Hoje"** (primeiro separador): **Atenção** (prontas por levantar, entregues por pagar, sinais por devolver, encomendas atrasadas, peças previstas para hoje, reclamações paradas, sessões de teste abertas, WOs paradas), resumo da Bancada (com **Aguarda Reparação** em destaque), **este mês** vs. mês anterior até ao mesmo dia (entregas, faturação, lucro, lucro médio) e por receber, recomendações do mês e atalhos (Nova WO, Importar relatório, Novo gasto). **Os valores e o nome de quem mais recomendou abrem escondidos**: o olho mostra-os e voltam a esconder-se ao sair da app. Segue as regras comuns RF-HUB-42/43. Pedidos do site, reclamações, sessões de teste e "Importar relatório" entram com as suas partes. | • Cada número abre a lista filtrada.<br>• Sem pendentes, "Nada pendente".<br>• Abre da cache em < 1 s.<br>• As contagens estão sempre à vista; o cliente nunca vê faturação nem lucro. |
| **RF-TECH-91** | **Dashboard do Hub (módulo Tech)** com todos os indicadores de [dashboards-alerts.md](04-domain/dashboards-alerts.md), incluindo encomendas em curso, reclamações por resolver e recomendações, com *drill-down*. | • Os valores coincidem com `tech-profit.json`, `tech-warranty.json` e `tech-referrals.json`. |

## E9 — RGPD

### US-TECH-24 — Anonimizar clientes inativos · `M` · R5

**Como** dono, **quero** anonimizar os clientes sem WO há mais de 5 anos **para** cumprir o RGPD sem perder as estatísticas.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-56** | **Hub → "Rever clientes inativos"**: lista de clientes com a última WO há mais de 5 anos e sem WOs abertas. | • Só disponível no Hub (decisão da Fase 4). |
| **RF-TECH-57** | **Anonimizar** (com confirmação): nome → "Cliente anonimizado", apaga telefone, email e notas; limpa o SN/IMEI dos equipamentos e os `clientSnapshot` das WOs; **apaga do Drive os PDFs dessas WOs** (contêm dados pessoais). Mantém fotos do equipamento, valores e estatísticas. | • Irreversível; a confirmação exige escrever "ANONIMIZAR". |
| **RF-TECH-58** | Cada anonimização gera uma entrada em `audit/` (sem dados pessoais: só o ID e o número de WOs afetadas). | • RF-HUB-38. |

## E10 — Segurança da app

### US-TECH-25 — Proteção configurável · `S` · R2

**Como** dono, **quero** poder ativar a biometria e bloquear screenshots **para** proteger os dados dos clientes, sem perder a rapidez na bancada.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-59** | **Biometria opcional** (desligada por defeito), com as mesmas regras da Finance quando ativa (arranque e > 2 min em segundo plano). | • A definição fica em `tech/main.security.biometricLock`, com uma cópia no telemóvel para valer logo ao abrir, mesmo sem rede.<br>• Para a ligar, a app pede primeiro a impressão digital ou o PIN. |
| **RF-TECH-60** | **`FLAG_SECURE` opcional** (desligado por defeito), para permitir screenshots rápidos de diagnósticos e resumos. | • Mudar a definição aplica-se de imediato. |
| **RF-TECH-61** | Logs e Crashlytics **sem dados de clientes** (nomes, telefones, SN/IMEI, descrições). | • Mesma regra de lint da Finance. |

## E11 — Site público

Os dados do site estão num projeto Firebase separado ([ADR-0015](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0015-public-site-separate-project.md)). As regras completas estão em [public-site.md](04-domain/public-site.md) e as páginas no [castros-site](https://github.com/castros-labs/castros-site/tree/main/docs).

### US-TECH-31 — Transformar um pedido do site numa reparação · `S` · S2

**Como** dono, **quero** ver os pedidos de orçamento no "Hoje" e convertê-los com um toque **para** responder depressa e não copiar dados à mão.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-92** | **Pedidos de orçamento no "Hoje"**, em primeiro lugar na "Atenção", com resposta pelo contacto escolhido (WhatsApp, chamada ou e-mail), estado recebido/contactado e apagar. Os pedidos com mais de 90 dias são apagados ao abrir a app. | • Um pedido novo aparece sem reabrir a app.<br>• Com o projeto do site em baixo, o "Hoje" abre na mesma e indica que os pedidos não estão disponíveis. |
| **RF-TECH-93** | **Converter em cliente + WO**: abre a receção já preenchida, com aviso de cliente duplicado e "quem recomendou" preenchido. A WO usa o identificador do pedido, que só é apagado depois de a WO estar confirmada no servidor. | • Repetir uma conversão interrompida abre a WO existente e não cria outra.<br>• O texto do visitante aparece como texto simples. |

### US-TECH-32 — Deixar o cliente acompanhar sem me telefonar · `S` · S2

**Como** dono, **quero** que o estado da WO chegue sozinho ao site **para** o cliente o consultar quando quiser.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-94** | **Acompanhamento público**: a cada mudança de estado, atualiza um documento por contacto do cliente, só com o estado, o tipo de equipamento e as datas. As escritas falhadas repetem-se ao abrir a app ou quando a rede volta. Mudar o contacto, apagar a WO ou anonimizar o cliente apaga os documentos antigos. | • Os identificadores coincidem com `public-tracking.json`.<br>• Duas mudanças de estado sem rede deixam no site só a última.<br>• Uma WO provisória não aparece no site.<br>• Depois de anonimizar, a pesquisa não encontra nada. |
| **RF-TECH-95** | **Link de acompanhamento** (`/acompanhar?wo=WO-0042`) nas mensagens de receção e de equipamento pronto, por WhatsApp e e-mail. | • O link nunca contém o contacto.<br>• Sem número definitivo, a mensagem não leva link. |

### US-TECH-33 — Pedir uma avaliação e saber de onde vêm os clientes · `C` · S2

**Como** dono, **quero** pedir uma avaliação a quem recebeu o equipamento e registar quem chegou pelo cartão ou pelo site **para** ganhar confiança junto de novos clientes e saber o que funciona.

| RF | Descrição | Critérios de aceitação |
|---|---|---|
| **RF-TECH-96** | **"Pedir avaliação"** numa WO entregue: cria um convite único e abre o WhatsApp ou o e-mail com o link. Partilhar de novo usa o mesmo link. | • Só existe um convite por WO.<br>• O convite não tem nome nem número da WO.<br>• Nada é enviado sem um toque do dono. |
| **RF-TECH-97** | **Origens "Site" e "Cartão de visita"** em "Quem recomendou?" (RF-TECH-87) e nas estatísticas (RF-TECH-89). | • Não contam como "boca a boca".<br>• A resposta do formulário preenche a origem do cliente novo. |
