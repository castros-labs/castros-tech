# Matriz de rastreabilidade — castro's tech

> Tipos: **U** unitário (domínio) · **V** vetor partilhado · **W** widget · **I** integração (emulador) · **S** snapshot/golden (PDF) · **E** smoke E2E no Hub · **G** Gherkin · **M** manual. Cada RF tem pelo menos o caso `TC-TECH-NN`. A ordem segue os épicos (os IDs são estáveis).

| US | RF | Resumo | Caso de teste | Tipo | Gherkin / vetor |
|---|---|---|---|---|---|
| US-TECH-01 | RF-TECH-01 | Cliente: nome (obrigatório), telefone (E.164, opcional), email (opcional), notas | TC-TECH-01 | U+I+V+G | CLI-01, CLI-04, CLI-05, `phone-numbers.json` |
| US-TECH-01 | RF-TECH-02 | Pesquisa normalizada (sem acentos nem maiúsculas) por nome ou telefone | TC-TECH-02 | U+I+G | CLI-02, CLI-03 |
| US-TECH-01 | RF-TECH-03 | Atalhos de WhatsApp (wa.me/<número>) e chamada (tel:) na ficha do cliente e na WO. | TC-TECH-03 | W | — |
| US-TECH-02 | RF-TECH-04 | Equipamento | TC-TECH-04 | I+G | CLI-05 |
| US-TECH-02 | RF-TECH-05 | Histórico do equipamento e do cliente: lista de WOs (estado, datas, valor, resolução). | TC-TECH-05 | I | — |
| US-TECH-29 | RF-TECH-87 | "Quem recomendou?" ao criar um cliente | TC-TECH-87 | W+I+G | REF-01, REF-02, REF-04 |
| US-TECH-29 | RF-TECH-88 | Alterar o recomendador mais tarde (contagem e histórico) | TC-TECH-88 | U+V+G | REF-03, `tech-referrals.json` |
| US-TECH-29 | RF-TECH-89 | Ranking de recomendadores, boca a boca e agradecimentos | TC-TECH-89 | U+V+G | REF-05, `tech-referrals.json` |
| US-TECH-03 | RF-TECH-06 | Nova WO | TC-TECH-06 | W+I+G | REP-01, REP-02, REP-08 |
| US-TECH-03 | RF-TECH-07 | Numeração | TC-TECH-07 | U+I+G | REP-03, REP-04 |
| US-TECH-03 | RF-TECH-08 | Fotos de entrada (tipo Entrada/Danos) logo na receção | TC-TECH-08 | I | — |
| US-TECH-04 | RF-TECH-09 | Máquina de estados (8 principais + 2 laterais) com as transições e as condições de wo… | TC-TECH-09 | U+V+G | REP-05…07, `tech-work-orders.json` |
| US-TECH-04 | RF-TECH-10 | Cada mudança acrescenta {estado, data} a statusHistory (máximo de 50), atualiza lastS… | TC-TECH-10 | I+G | REP-06, REP-09 |
| US-TECH-04 | RF-TECH-11 | Bancada (app e Hub) | TC-TECH-11 | W+E+G | REP-10 |
| US-TECH-05 | RF-TECH-12 | Janela de emissão de orçamento (euros inteiros, total múltiplo de 5 €) | TC-TECH-12 | W+I+V+G | ORC-06, ORC-14, ORC-18…23, ORC-25…27, `tech-pricing.json`, `tech-work-orders.json` |
| US-TECH-05 | RF-TECH-62 | Regra de margem automática por peça, arredondada ao euro | TC-TECH-62 | U+V+G | ORC-01…05, `tech-pricing.json` |
| US-TECH-05 | RF-TECH-63 | Margem manual por linha | TC-TECH-63 | U+W+V+G | ORC-07, `tech-pricing.json` |
| US-TECH-05 | RF-TECH-64 | Oferta: checkbox por linha | TC-TECH-64 | U+V+G | ORC-06, `tech-pricing.json` |
| US-TECH-05 | RF-TECH-65 | Comparação com as lojas de referência pelo total final | TC-TECH-65 | U+V+G | ORC-06, ORC-10, `tech-pricing.json` |
| US-TECH-05 | RF-TECH-66 | Visibilidade: custos, margens, lucro e concorrência só nas vistas internas | TC-TECH-66 | U+S+G | ORC-14 |
| US-TECH-05 | RF-TECH-69 | Total múltiplo de 5 €, alvo por escalões face à concorrência, subida até ao alvo, descida de 5 € acima do teto (lucro mínimo 20 €) | TC-TECH-69 | U+V+G | ORC-08…10, ORC-15…17, `tech-pricing.json` |
| US-TECH-26 | RF-TECH-68 | Base de preços alimentada pelos orçamentos, com preços das lojas de referência | TC-TECH-68 | U+I+G | ORC-12, ORC-13, ORC-24, ORC-28…30 |
| US-TECH-06 | RF-TECH-13 | Uma WO cancelada passa ao estado Concluída com a observação "Cancelada" + motivo (lis… | TC-TECH-13 | U+I+V+G | CAN-01, CAN-10, CAN-11, REP-07, `tech-profit.json` |
| US-TECH-06 | RF-TECH-70 | Peças de uma WO cancelada: inventário ou devolução, prejuízo com o cálculo | TC-TECH-70 | U+V+G | CAN-02…05, CAN-07…09, CAN-12, `tech-pricing.json`, `tech-cancelled-parts.json` |
| US-TECH-27 | RF-TECH-74 | Código de desbloqueio na receção e no cartão do equipamento | TC-TECH-74 | W+I+G | COD-01, COD-04, COD-05 |
| US-TECH-27 | RF-TECH-75 | Guardado no equipamento; "Código … · Ainda é este?" visível (padrão desenhado); sem apagamento | TC-TECH-75 | U+W+G | COD-03, COD-04, COD-06 |
| US-TECH-27 | RF-TECH-76 | Escondido até "Mostrar"; sem copiar | TC-TECH-76 | W+G | COD-02 |
| US-TECH-27 | RF-TECH-77 | Nunca em PDFs, mensagens ou exportações; apagar manual e na anonimização | TC-TECH-77 | U+I+G | COD-05, COD-07 |
| US-TECH-28 | RF-TECH-78 | Garantia pergunta se é preciso o código | TC-TECH-78 | W+G | GAR-01, GAR-02 |
| US-TECH-28 | RF-TECH-79 | Reclamação (RMA) com vídeo obrigatório, n.º de RMA, envio com tracking e resultado | TC-TECH-79 | U+W+I+V+G | GAR-03, GAR-04, GAR-14…17, GAR-21, `tech-warranty.json` |
| US-TECH-28 | RF-TECH-80 | Vídeos da avaria: ≤ 200 MB, 5 por WO, sem localização, upload resumível só em Wi-Fi | TC-TECH-80 | I+G | GAR-10, GAR-19 |
| US-TECH-28 | RF-TECH-83 | Exceção sempre possível; aviso de recusa provável depois de 30 dias | TC-TECH-83 | U+V+G | GAR-08, GAR-09 |
| US-TECH-28 | RF-TECH-84 | Reembolso dos portes só com avaria confirmada, limitado pelo fornecedor; movimentos na ponte | TC-TECH-84 | U+I+V+G | GAR-05…07, GAR-17, GAR-18, `tech-warranty.json`, `tech-profit.json` |
| US-TECH-28 | RF-TECH-86 | Painel de reclamações por resolver e alerta claimStalled | TC-TECH-86 | U+W+V+G | GAR-20, `tech-dates-alerts.json` |
| US-TECH-07 | RF-TECH-14 | Garantia da reparação ativa por defeito, 90 dias (configurável por WO) | TC-TECH-14 | U+V+G | REP-05, GAR-11, GAR-12, `tech-dates-alerts.json`, `tech-work-orders.json` |
| US-TECH-07 | RF-TECH-15 | Em Garantia: só a partir de Entregue e dentro do prazo (fora do prazo, exige confirma… | TC-TECH-15 | U+I+G | GAR-01, GAR-11…13 |
| US-TECH-08 | RF-TECH-16 | Peça com fornecedor e estado da encomenda (pendente de compra → encomendada → rececionada → instalada) | TC-TECH-16 | U+I+G | ENC-01, ENC-02, ENC-05…12, `tech-part-orders.json`, ORC-19, ORC-20, ORC-23 |
| US-TECH-08 | RF-TECH-17 | Linhas só de portes ou de custos de devolução (preço 0, portes > 0). | TC-TECH-17 | U | — |
| US-TECH-08 | RF-TECH-18 | Garantia do fornecedor a contar da receção, com o prazo do fornecedor | TC-TECH-18 | U+V | `tech-warranty.json` |
| US-TECH-08 | RF-TECH-19 | Fatura do fornecedor ligada à compra (peças, lote ou gasto), em PDF no Drive | TC-TECH-19 | U+I+V+G | FAT-01…08, `tech-documents.json` |
| US-TECH-08 | RF-TECH-81 | Fornecedores com garantia por defeito e limite de reembolso dos portes | TC-TECH-81 | E+W | — |
| US-TECH-08 | RF-TECH-82 | A WO segue as peças: Aguarda Peças → Aguarda Reparação | TC-TECH-82 | U+V+G | ENC-01, ENC-03, ENC-10, `tech-warranty.json` |
| US-TECH-08 | RF-TECH-85 | Alerta de encomenda atrasada | TC-TECH-85 | U+V+G | ENC-04, AVI-01, AVI-04, `tech-dates-alerts.json` |
| US-TECH-09 | RF-TECH-20 | Entrada de lote | TC-TECH-20 | U+V+G | STK-01, STK-02, STK-08, `tech-stock.json` |
| US-TECH-09 | RF-TECH-21 | Consumo numa WO (peça com origem "stock") | TC-TECH-21 | U+I+G | STK-03…05, STK-09, STK-10 |
| US-TECH-09 | RF-TECH-22 | Lista de stock com a quantidade, o custo médio, o valor em stock e um alerta de stock… | TC-TECH-22 | I+G | STK-06, STK-07 |
| US-TECH-09 | RF-TECH-71 | Peças guardadas de WOs canceladas consumidas primeiro com custo 0 | TC-TECH-71 | U+V+G | CAN-06, `tech-stock.json` |
| US-TECH-10 | RF-TECH-23 | Aba "Consumíveis & Ferramentas" | TC-TECH-23 | U+I+V+G | GAS-01, GAS-02, `tech-overhead.json` |
| US-TECH-10 | RF-TECH-67 | Gestão na aba | TC-TECH-67 | U+I+V+G | GAS-03…08, `tech-overhead.json` |
| US-TECH-11 | RF-TECH-24 | Mão de obra 20,00 € por defeito; absorve o arredondamento e o ajuste; total escrito à mão… | TC-TECH-24 | U+V+G | ORC-11, `tech-pricing.json` |
| US-TECH-12 | RF-TECH-25 | Pagamento | TC-TECH-25 | U+I+V+G | PAG-01…04, PAG-10, `tech-payments.json` |
| US-TECH-12 | RF-TECH-26 | Estado do pagamento | TC-TECH-26 | U+V+G | PAG-02, `tech-pricing.json`, `tech-payments.json` |
| US-TECH-12 | RF-TECH-27 | Reembolso (ex. | TC-TECH-27 | U+I+V+G | PAG-04, PAG-05, `tech-payments.json` |
| US-TECH-13 | RF-TECH-28 | Lucro por WO (interno); numa WO cancelada, − prejuízo | TC-TECH-28 | U+V+G | PAG-11, ENC-11, `tech-part-orders.json`, `tech-pricing.json`, `tech-payments.json` |
| US-TECH-13 | RF-TECH-29 | Lucro mensal e anual contado pela data de entrega | TC-TECH-29 | U+I+V+G | LUC-01…04, LUC-06, `tech-profit.json` |
| US-TECH-13 | RF-TECH-30 | Totais do mês calculados na hora, sem ficarem guardados | TC-TECH-30 | U+I+V+G | LUC-02…04, `tech-profit.json` |
| US-TECH-14 | RF-TECH-31 | Gera eventos bridge/main/events com ID determinístico para | TC-TECH-31 | U+I+V+G | PAG-06, PAG-09, ENC-05…09, GAS-01, GAS-02, `tech-part-orders.json`, `tech-payments.json`, `tech-overhead.json` |
| US-TECH-14 | RF-TECH-32 | Origens de dinheiro (fundingSources) configuráveis nas definições da Tech (ex. | TC-TECH-32 | I+G | PAG-12 |
| US-TECH-14 | RF-TECH-33 | Alterar ou anular um movimento cujo evento já foi confirmado gera um estorno (-rev-k)… | TC-TECH-33 | U+I+V+G | PAG-07, PAG-08, ENC-05, ENC-06, GAS-03…05, `tech-payments.json`, `tech-overhead.json` |
| US-TECH-15 | RF-TECH-34 | Tipos: Entrada/Danos, Durante, Saída | TC-TECH-34 | W+I+V+G | FOT-01…07, `tech-documents.json` |
| US-TECH-16 | RF-TECH-35 | PDF Comprovativo de Receção (opcional) | TC-TECH-35 | S+V+G | DOC-01, DOC-08, `tech-documents.json` |
| US-TECH-17 | RF-TECH-36 | PDF Resumo de Reparação | TC-TECH-36 | S+V+G | DOC-02, DOC-03, DOC-07, `tech-documents.json` |
| US-TECH-17 | RF-TECH-37 | Checkbox "Incluir diagnóstico" | TC-TECH-37 | S | — |
| US-TECH-17 | RF-TECH-38 | Partilhar (folha de partilha do Android | TC-TECH-38 | M+G | DOC-05, DOC-06, DOC-09, FOT-02, FOT-06 |
| US-TECH-17 | RF-TECH-39 | Versões: cada geração cria documents/{id} com uma versão incremental | TC-TECH-39 | I+V+G | DOC-04…06, DOC-08, `tech-documents.json` |
| US-TECH-18 | RF-TECH-40 | "Nova sessão de teste": token opaco, n.º da sessão, fase, estado aberta | TC-TECH-40 | U+I | QR-01, QR-16 |
| US-TECH-18 | RF-TECH-41 | QR CTP1 em ecrã inteiro + código escrito em grupos de 4 | TC-TECH-41 | W | — |
| US-TECH-18 | RF-TECH-72 | Histórico de sessões de teste da WO (aberta, importada, cancelada) | TC-TECH-72 | W+I+G | QR-13, QR-16 |
| US-TECH-18 | RF-TECH-73 | Cancelar sessão na Tech com motivo obrigatório; alerta de sessão aberta > 24 h | TC-TECH-73 | U+I+G | QR-14, QR-15 |
| US-TECH-19 | RF-TECH-42 | Leitor de QR (câmara) com suporte para multi-parte ("2/3 lidos"), mantendo as partes … | TC-TECH-42 | W+I+G | QR-03 |
| US-TECH-19 | RF-TECH-43 | Descodificação e validação segundo o contrato CT1 | TC-TECH-43 | U+V+G | QR-04…08, QR-12, `qr-codec.json` |
| US-TECH-19 | RF-TECH-44 | Associação à WO e à sessão pelo token; sessão fechada → nova sessão | TC-TECH-44 | I+G | QR-01, QR-02, QR-16 |
| US-TECH-19 | RF-TECH-45 | Fase herdada da sessão; relatório de cancelamento nunca fica ativo | TC-TECH-45 | U+G | QR-01, QR-13 |
| US-TECH-19 | RF-TECH-46 | Versões | TC-TECH-46 | I+G | QR-09 |
| US-TECH-19 | RF-TECH-47 | Duplicados | TC-TECH-47 | I+G | QR-10 |
| US-TECH-20 | RF-TECH-48 | Comparação pré/pós por código de teste | TC-TECH-48 | U+V+G | QR-11, `tech-comparison.json` |
| US-TECH-21 | RF-TECH-49 | As checklists vêm do catálogo publicado (testes com a plataforma tech, perfis CONSOLE… | TC-TECH-49 | I | — |
| US-TECH-21 | RF-TECH-50 | Cada passo é marcado Passou / Falhou / Não aplicável, com nota opcional | TC-TECH-50 | I | — |
| US-TECH-22 | RF-TECH-51 | Indicadores: reparações por categoria e por mês; faturação vs | TC-TECH-51 | I+V+G | LUC-01, LUC-05, HOJ-04, `tech-profit.json` |
| US-TECH-22 | RF-TECH-52 | Fonte: o que a app já tem no telemóvel | TC-TECH-52 | I+G | LUC-06 |
| US-TECH-23 | RF-TECH-53 | WO parada | TC-TECH-53 | U+V+G | REP-10, AVI-01…04, `tech-dates-alerts.json` |
| US-TECH-23 | RF-TECH-54 | Pronta por levantar há ≥ 7 dias (configurável) | TC-TECH-54 | U+V+G | REP-10, AVI-01…04, `tech-dates-alerts.json` |
| US-TECH-23 | RF-TECH-55 | Entregue por pagar (estado do pagamento diferente de Pago) | TC-TECH-55 | U+I+V+G | AVI-01…03, AVI-05, `tech-dates-alerts.json` |
| US-TECH-30 | RF-TECH-90 | Ecrã "Hoje" da app Tech (atenção, bancada, mês, recomendações, atalhos) | TC-TECH-90 | W+I+V+G | HOJ-01…07, `tech-dates-alerts.json`, `tech-profit.json`, `tech-referrals.json` |
| US-TECH-30 | RF-TECH-91 | Dashboard do módulo Tech no Hub com drill-down | TC-TECH-91 | E+V | `tech-profit.json`, `tech-warranty.json`, `tech-referrals.json` |
| US-TECH-24 | RF-TECH-56 | Hub → "Rever clientes inativos" | TC-TECH-56 | E | — |
| US-TECH-24 | RF-TECH-57 | Anonimizar (com confirmação) | TC-TECH-57 | I | — |
| US-TECH-24 | RF-TECH-58 | Cada anonimização gera uma entrada em audit/ (sem dados pessoais | TC-TECH-58 | I | — |
| US-TECH-25 | RF-TECH-59 | Biometria opcional (desligada por defeito), com as mesmas regras da Finance quando at… | TC-TECH-59 | M | — |
| US-TECH-25 | RF-TECH-60 | FLAG_SECURE opcional (desligado por defeito), para permitir screenshots rápidos de di… | TC-TECH-60 | M | — |
| US-TECH-25 | RF-TECH-61 | Logs e Crashlytics sem dados de clientes (nomes, telefones, SN/IMEI, descrições). | TC-TECH-61 | U | — |
| US-TECH-31 | RF-TECH-92 | Pedidos de orçamento no "Hoje", resposta e limpeza aos 90 dias | TC-TECH-92 | I | — |
| US-TECH-31 | RF-TECH-93 | Conversão em cliente + WO sem duplicar | TC-TECH-93 | I+G | SITE-01, SITE-02 |
| US-TECH-32 | RF-TECH-94 | `publicTracking` por contacto, repetível e apagado na anonimização | TC-TECH-94 | U+V+I+G | SITE-03…05, `public-tracking.json` |
| US-TECH-32 | RF-TECH-95 | Link de acompanhamento nas mensagens, sem contacto | TC-TECH-95 | U | — |
| US-TECH-33 | RF-TECH-96 | Convite de avaliação único por WO | TC-TECH-96 | I+G | SITE-06 |
| US-TECH-33 | RF-TECH-97 | Origens "Site" e "Cartão de visita" | TC-TECH-97 | U+W | — |

## Cobertura dos RNF globais relevantes

| RNF | Verificação |
|---|---|
| RNF-06 (importação QR < 3 s) | TC-TECH-42 instrumentado com 60 testes |
| RNF-07 (offline-first) | TC-TECH-06, 07, 21, 25, 68 em modo de avião |
| RNF-16 (QR não confiável) | TC-TECH-43 + fuzz tests do codec |
| RNF-19 (minimização/RGPD) | TC-TECH-57, 61, 66, 94 |
| RNF-24 (fronteiras) | `import_lint`: nenhum import de finance |
