# Critérios de aceitação em Gherkin

Onze fluxos críticos: **ordens de reparação**, **pagamentos**, **orçamento com margem, ofertas e concorrência**, **peças de uma WO cancelada**, **importação do relatório QR**, **código de desbloqueio**, **encomendas**, **garantias**, **recomendações**, **clientes e equipamentos** e **site público**. Os valores coincidem com `tech-work-orders.json`, `tech-pricing.json`, `tech-payments.json`, `tech-stock.json`, `qr-codec.json` e `public-tracking.json` em `castros-hub/contracts/test-vectors/`.

## Funcionalidade: Orçamento com margem por peça

```gherkin
# language: pt
Funcionalidade: Emitir um orçamento a partir do custo das peças
  Como dono
  Quero lançar o custo base das peças e deixar a app calcular o preço ao cliente
  Para garantir margem sem perder competitividade, sem nunca mostrar custos ao cliente

  Contexto:
    Dadas as definições de preço: 10% até 50 €, 6% de 50 € a 150 €, 3% acima, margem mínima 1,00 €
    E os preços ao cliente arredondados ao euro para cima e os totais a múltiplos de 5 €
    E a mão de obra pré-definida de 20,00 €
    E o alvo face à loja de referência mais barata por escalões: 85% dos primeiros 50 €, 80% de 50 € a 150 €, 75% de 150 € a 300 €, 70% acima
    E o teto igual ao alvo mais 10% do preço da loja, com lucro mínimo de 20,00 €

  Esquema do Cenário: ORC-01 a ORC-05 — margem automática degressiva
    Quando adiciono uma peça com custo base de <custo>
    Então o preço ao cliente é <preço>
    E o painel interno mostra a margem de <margem>

    Exemplos:
      | custo    | preço | margem  |
      | 5,00 €   | 6 €   | 1,00 €  |
      | 12,40 €  | 14 €  | 1,60 €  |
      | 100,00 € | 108 € | 8,00 €  |
      | 250,00 € | 264 € | 14,00 € |
      | 50,01 €  | 56 €  | 5,99 €  |

  Cenário: ORC-06 — película oferecida absorvida pelo ecrã
    Dado que a Loja B cobra 79,90 € pela troca de ecrã do "Modelo X1"
    Quando adiciono "Ecrã Modelo X1" com custo 38,50 €
    E adiciono "Película de vidro" com custo 2,50 € marcada como "Oferta"
    Então o cliente vê "Ecrã · 46 €" e "Película de vidro · Oferta · 0 €"
    E o total do orçamento é 70 € com mão de obra de 24 €
    E o estado da comparação é "87,6% da Loja B"
    E o lucro interno previsto é 29,00 €

  Cenário: ORC-07 — margem manual de 150%
    Quando adiciono "Ecrã aftermarket" com custo 20,00 € e margem manual de 150%
    Então o preço ao cliente é 50 €

  Cenário: ORC-08 — abaixo do alvo sobe de 5 em 5 até o atingir
    Dado que a Loja A cobra 89,00 € e a Loja B 79,00 € pela troca de bateria do "Modelo X1"
    Quando adiciono "Bateria Modelo X1" com custo 23,66 €, "Adesivo" não comparável com custo 1,50 € e portes de 6,17 €
    Então o total arredondado é 60 € e o alvo é 65,70 € com teto de 73,60 €
    E o total do orçamento passa a 70 € (88,6%) com mão de obra de 33 €

  Cenário: ORC-09 — acima do teto desce 5 € se o lucro o permitir
    Dado que a Loja A cobra 139,00 € pela troca de ecrã do "Modelo X2"
    Quando adiciono "Ecrã Modelo X2" com custo 100,00 €
    Então o total arredondado é 130 €, acima do teto de 127,60 €
    E o total do orçamento passa a 125 € com lucro de 25,00 €

  Cenário: ORC-10 — o lucro mínimo impede a descida e o preço fica acima da concorrência
    Dado que a Loja B cobra 29,99 € pela troca do conector de carga do "Modelo X1"
    Quando adiciono "Conector de carga Modelo X1" com custo 7,00 €
    Então o total do orçamento fica em 30 €
    E aparece o alerta "Preço acima da concorrência"
    E o painel explica "−5 € deixaria um lucro de 18,00 €, abaixo do mínimo de 20,00 €"

  Cenário: ORC-15 — muito abaixo da concorrência sobe de 5 em 5
    Dado que a Loja A cobra 89,99 € pelo ecrã e 89,00 € pela bateria do "Modelo X1" e a Loja B não tem preço para a bateria
    Quando adiciono "Ecrã Modelo X1" com custo 38,50 € e "Bateria Modelo X1" com custo 23,66 €
    Então o total arredondado é 90 € e o alvo é 144,24 € (80,6% de 178,99 €)
    E o total do orçamento passa a 145 € (81,0%) com mão de obra de 75 €

  Cenário: ORC-16 — a subida nunca passa o teto
    Dado que a Loja B cobra 30,00 € pela troca do botão de volume do "Modelo X1"
    Quando adiciono "Botão de volume Modelo X1" com custo 3,00 €
    Então o total arredondado é 25 €, abaixo do alvo de 25,50 €
    E o total do orçamento fica em 25 € porque 30 € passaria o teto de 28,50 €

  Cenário: ORC-17 — quanto mais cara a reparação, menor a percentagem
    Quando a loja mais barata cobra <preço da loja>
    Então o alvo é <alvo> (<percentagem>)

    Exemplos:
      | preço da loja | alvo     | percentagem |
      | 30,00 €       | 25,50 €  | 85%         |
      | 79,90 €       | 66,42 €  | 83,1%       |
      | 178,99 €      | 144,24 € | 80,6%       |
      | 500,00 €      | 375,00 € | 75%         |

  Cenário: ORC-11 — total escrito à mão
    Dado o orçamento do cenário ORC-06
    Quando escrevo o total de 80 €
    Então a mão de obra passa a 34 €
    E aparece o alerta "Preço acima da concorrência"
    Mas se escrever o total de 82 €
    Então o valor é recusado com "O total tem de ser múltiplo de 5 €"

  Cenário: ORC-12 — o orçamento alimenta a base de preços
    Dado que "Ventoinha Modelo Y1" ainda não existe na base de preços
    Quando a adiciono a um orçamento com custo 12,90 €
    Então a janela pede o preço na Loja A e na Loja B, que são opcionais
    E se os deixar vazios, o estado da comparação é "Sem referência completa" e o total é 35 €
    E ao enviar o orçamento a base de preços passa a ter "Ventoinha Modelo Y1" com o último custo 12,90 €

  Cenário: ORC-13 — preço de referência desatualizado
    Dado que o preço da Loja A para "Ecrã Modelo X1" foi registado há 75 dias
    Quando adiciono "Ecrã Modelo X1" a um orçamento
    Então o preço é usado na comparação com a etiqueta "desatualizado"
    E a janela pede um preço atualizado

  Cenário: ORC-14 — o cliente nunca vê custos, margens nem concorrência
    Dado o orçamento do cenário ORC-06
    Quando carrego em "Enviar por WhatsApp"
    Então a mensagem contém "46 €", "Oferta" e "70 €"
    E não contém "38,50", "2,50", "margem", "lucro", "Loja A" nem "Loja B"
    E a WO passa a "Aguarda Aprovação" com o snapshot do orçamento guardado

  Cenário: ORC-18 — rascunho
    Dado um orçamento a meio, com duas peças
    Quando saio da janela sem o enviar
    Então a WO continua em "Em Diagnóstico" e o botão passa a "Continuar orçamento"
    E ao voltar encontro as duas peças

  Cenário: ORC-27 — rascunho no Hub
    Dado um orçamento a meio no Hub, com alterações por guardar
    Quando saio da janela
    Então o Hub pergunta se quero guardar o rascunho, sair sem guardar ou continuar
    E se guardar, encontro o mesmo rascunho na app

  Cenário: ORC-19 — o cliente aprova
    Dado o orçamento do cenário ORC-06, enviado, com as duas peças por comprar
    Quando carrego em "Cliente aprovou" e confirmo a data
    Então a WO passa a "Aguarda Peças" com o valor de 70 € e mão de obra de 24 €
    E tem as duas peças "Por comprar", com o preço ao cliente congelado
    Mas se já tiver todas as peças, passa a "Aguarda Reparação"

  Cenário: ORC-20 — chega a última peça
    Dada uma WO em "Aguarda Peças" com uma peça por chegar
    Quando carrego em "Chegou"
    Então a WO passa sozinha a "Aguarda Reparação" com a nota "Todas as peças rececionadas"
    E "Desfazer" volta a "Aguarda Peças" com a peça por comprar

  Cenário: ORC-21 — outra avaria depois de aprovado
    Dada uma WO em "Aguarda Reparação" com 70 € aprovados
    Quando envio um novo orçamento com mais uma bateria e o motivo "Bateria gasta"
    Então a WO volta a "Aguarda Aprovação"
    E o histórico guarda "Novo orçamento (antes 70 €): Bateria gasta"
    E as peças que já chegaram continuam na WO

  Cenário: ORC-22 — o cliente recusa o novo orçamento
    Dado o novo orçamento do cenário ORC-21
    Quando carrego em "Cliente recusou" e depois em "Repor o aprovado"
    Então a WO volta a "Aguarda Reparação" com o orçamento de 70 €
    E em alternativa posso concluí-la como cancelada

  Cenário: ORC-23 — voltar atrás da aprovação
    Dada uma WO com o orçamento aprovado
    Quando volto atrás para "Aguarda Aprovação" com um motivo
    Então o orçamento fica por aprovar e as peças por comprar saem da WO
    Mas as que já chegaram ficam na WO, como custo

  Cenário: ORC-24 — a mesma peça em dois aparelhos
    Dado que um telemóvel sem rede orçamenta o "Conector de carga" do "Modelo L5" com o preço da Loja B
    E que entretanto outro aparelho cria a mesma peça com o preço da Loja A
    Quando a rede volta
    Então a base de preços tem uma só peça, com os preços das duas lojas e as duas reparações

  Cenário: ORC-25 — o orçamento mudou noutro aparelho
    Dado que tenho aberta a pergunta "O cliente aprovou"
    Quando outro aparelho substitui o orçamento e eu confirmo
    Então nada é gravado e a app avisa "A reparação foi alterada entretanto."

  Cenário: ORC-26 — enviar e aprovar sem rede
    Dado que o telemóvel está sem rede
    Quando envio um orçamento, o aprovo e fecho a app
    Então, com a rede de volta, o orçamento, as peças e a base de preços chegam uma só vez

  Cenário: ORC-28 — atualizar os preços de várias peças no Hub
    Dado que escrevi no Hub os preços da Loja A de três peças
    E que entretanto outro aparelho mudou o preço da Loja A de uma delas
    Quando guardo
    Então duas peças ficam com os preços novos, vistos hoje
    E a terceira não é gravada, e o Hub diz qual é, com "Ver como ficou"

  Cenário: ORC-29 — juntar duas peças repetidas no Hub
    Dado o "Ecrã" do "Marca A X10" com a Loja A a 89,99 € de 20/12 e a Loja B a 79,90 € de 02/10
    E o "Ecrã" do "MarcaA X10" com a Loja B a 82,90 € de 28/12 e o orçamento mais recente
    Quando as junto, ficando a do "Marca A X10", e confirmo
    Então ela fica com a Loja A a 89,99 € e a Loja B a 82,90 €
    E com o custo e o preço ao cliente do orçamento mais recente, e o histórico e as reparações das duas
    E a outra desaparece do Hub e dos telemóveis

  Cenário: ORC-30 — o nome antigo volta a ser usado
    Dado que juntei a peça do "MarcaA X10" à do "Marca A X10"
    Quando envio um orçamento com essa peça no "MarcaA X10"
    Então a peça com o nome antigo volta a existir, só com esse orçamento
```

## Funcionalidade: Peças de uma WO cancelada

```gherkin
# language: pt
Funcionalidade: Decidir o destino das peças quando uma WO é cancelada
  Como dono
  Quero escolher entre guardar as peças ou devolvê-las ao fornecedor
  Para que o prejuízo da WO fique certo e visível

  Contexto:
    Dada a WO "WO-0042" com portes de 6,17 €
    E a peça "Ecrã" comprada a "Fornecedor A" por 38,50 €
    E a peça "Bateria" comprada a "Fornecedor A" por 23,66 €

  Cenário: CAN-01 — a app pergunta o destino de cada peça comprada
    Quando concluo a WO como "Cancelada" com o motivo "Peça indisponível"
    Então a app pergunta para "Ecrã" e "Bateria": "Guardar em inventário" ou "Devolver ao fornecedor"
    E oferece "Guardar todas", "Devolver todas" e "Decidir depois"

  Cenário: CAN-02 — guardar em inventário
    Dada apenas a peça "Ecrã"
    E o "Adesivo" retirado do stock por 1,50 €
    Quando escolho "Guardar em inventário" para o "Ecrã"
    Então o "Adesivo" volta ao stock sem custo para a WO
    E o "Ecrã" entra no stock com o custo já contabilizado
    E a WO mostra "38,50 + 6,17 + 0 − 0 = 44,67 €" e lucro de −44,67 €

  Cenário: CAN-03 — devolver ao mesmo fornecedor
    Quando escolho "Devolver ao fornecedor" para as duas peças
    Então a app propõe um envio de devolução para "Fornecedor A"
    E quando indico portes de devolução de 4,50 € e reembolso de 62,16 €
    Então a WO mostra "62,16 + 6,17 + 4,50 − 62,16 = 10,67 €" e lucro de −10,67 €

  Cenário: CAN-04 — fornecedores diferentes, dois envios
    Dado que a "Bateria" foi comprada a "Fornecedor B" e os portes da WO são 10,16 €
    Quando devolvo as duas peças com portes de devolução de 4,50 € e 3,90 €
    Então a WO mostra lucro de −18,56 €

  Cenário: CAN-05 — misto
    Quando guardo a "Bateria" em inventário e devolvo o "Ecrã" com portes de 4,50 €
    Então a WO mostra "62,16 + 6,17 + 4,50 − 38,50 = 34,33 €" e lucro de −34,33 €

  Cenário: CAN-06 — a peça guardada não conta duas vezes
    Dado que o "Ecrã" da WO-0042 foi guardado em inventário
    Quando é usado na WO-0050
    Então o preço ao cliente da WO-0050 é calculado sobre 38,50 €
    E o custo dessa peça no lucro da WO-0050 é 0 com a nota "Custo já contabilizado na WO-0042"

  Cenário: CAN-07 — decidir depois
    Quando concluo a WO como "Cancelada" e escolho "Decidir depois"
    Então a WO mostra "Peças por decidir" e o prejuízo conta as duas peças
    E a Bancada encontra-a com o filtro "Peças por decidir"
    E posso decidir mais tarde em "Decidir peças"

  Cenário: CAN-08 — uma peça ainda a caminho
    Dado que o "Ecrã" foi encomendado e ainda não chegou
    Quando escolho "Guardar em inventário" para o "Ecrã"
    Então ele só entra no stock quando toco em "Chegou"

  Esquema do Cenário: CAN-09 — o reembolso que chega
    Dado que devolvi as duas peças com portes de 4,50 € e reembolso previsto de 62,16 €
    Quando <acontece>
    Então o prejuízo é <prejuízo>
    E <finance>

    Exemplos:
      | acontece                                | prejuízo | finance                              |
      | ainda não chegou                        | 10,67 €  | a Finance não recebe nenhum reembolso |
      | registo "Recebido" com 62,16 €          | 10,67 €  | a Finance recebe +62,16 €            |
      | registo "Recebido" com 55,94 €          | 16,89 €  | a Finance recebe +55,94 €            |
      | escolho "Não vai haver reembolso"       | 72,83 €  | a Finance não recebe nenhum reembolso |

  Cenário: CAN-10 — reabrir uma WO cancelada
    Dado que guardei a "Bateria" e devolvi o "Ecrã"
    Quando toco em "Reabrir"
    Então a "Bateria" sai do stock e volta à WO com o custo de 23,66 €
    E o "Ecrã" continua devolvido, com os portes e o reembolso como custo da WO

  Cenário: CAN-11 — reabrir com a peça já usada noutra WO
    Dado que a "Bateria" guardada foi usada na WO-0050
    Quando toco em "Reabrir" na WO-0042
    Então a app avisa que a "Bateria" não volta
    E o custo dela continua na WO-0042

  Cenário: CAN-12 — corrigir uma devolução que a Finance já confirmou
    Dado que a Finance confirmou os portes de devolução de 4,50 €
    Quando os corrijo para 5,00 €
    Então a Finance recebe um estorno de +4,50 € e um aviso de −5,00 €
```

## Funcionalidade: Stock

```gherkin
# language: pt
Funcionalidade: Saber o que há em casa e quanto custou
  Como dono
  Quero dar entrada de lotes e tirar peças para as reparações
  Para saber quantas tenho e o custo certo de cada reparação

  Cenário: STK-01 — entrada de um lote
    Quando registo 10 "Bateria" por 6,50 € no total, pagas da conta
    Então cada uma custa 0,65 €
    E a Finance recebe um aviso de −6,50 €

  Cenário: STK-02 — custo médio de dois lotes
    Dado que tenho 10 unidades a 0,53 €
    Quando entram 5 a 0,80 €
    Então fico com 15 unidades ao custo médio de 0,62 €

  Cenário: STK-03 — a peça só sai com a aprovação
    Dado um orçamento com uma "Bateria" marcada "Do stock"
    Quando o envio
    Então a quantidade em stock não muda
    E quando o cliente aprova, sai uma unidade ao custo médio

  Cenário: STK-04 — tirar mais do que há
    Dado que tenho 1 "Bateria"
    Quando uso 2 numa WO
    Então a app avisa que não chegam e deixa continuar
    E o artigo mostra −1 e pede para acertar a quantidade

  Cenário: STK-05 — a peça não foi precisa
    Quando toco em "Devolver ao stock" na peça da WO
    Então ela volta ao stock com o custo com que saiu
    E deixa de contar na WO

  Cenário: STK-06 — acertar a quantidade
    Dado que tenho 10 unidades a 0,65 €
    Quando conto 7 e indico o motivo
    Então a quantidade passa a 7 e o custo médio mantém-se

  Cenário: STK-07 — stock baixo
    Dado um artigo com o limite de 2 unidades
    Quando a quantidade desce para 2
    Então aparece como "Stock baixo" e no filtro com esse nome

  Cenário: STK-08 — anular uma entrada
    Dado que a Finance já confirmou a compra de um lote
    Quando toco em "Anular entrada"
    Então a quantidade e o custo médio são recalculados sem ela
    E a Finance recebe um estorno

  Cenário: STK-09 — dois telemóveis sem rede
    Dado que os dois telemóveis estão sem rede
    Quando um regista uma entrada de 10 e o outro tira 2 para uma WO
    Então, com a rede de volta, a quantidade soma os dois movimentos

  Cenário: STK-10 — a resposta do servidor perdeu-se
    Quando a mesma saída é enviada duas vezes
    Então só conta uma vez
```

## Funcionalidade: Importação do relatório QR

> O fluxo crítico desta app (Fase 1). O contrato está em [`qr-payload.schema.json`](https://github.com/castros-labs/castros-hub/blob/main/contracts/qr-payload.schema.json) e o envelope CT1 em [contracts/README](https://github.com/castros-labs/castros-hub/blob/main/contracts/README.md#the-ct1-qr-envelope). Os QR de exemplo estão em `contracts/test-vectors/qr-codec.json`.

```gherkin
# language: pt
Funcionalidade: Importar o relatório da Castro's Test para uma WO
  Como dono
  Quero ler o QR gerado no equipamento em teste
  Para anexar o diagnóstico à WO certa, sem rede e sem escrever

  Contexto:
    Dado a WO "WO-0042" em estado "Em Diagnóstico" para o equipamento "Marca A · Modelo X1" (Telemóvel)
    E o catálogo publicado na versão 1 disponível na cache da app
    E a app sem ligação à internet

  Cenário: QR-01 — importação da sessão de teste (fase herdada)
    Dado que abri na WO-0042 a sessão de teste #1 com a fase "pré"
    E que a Castro's Test leu esse QR e terminou a sessão
    Quando leio o QR do relatório com a câmara
    Então a pré-visualização mostra "WO-0042 · pré-reparação" sem me pedir a WO
    E mostra 25 testes: 21 Passou, 2 Falhou, 1 Ignorado, 1 Não aplicável
    E as falhas mostram as notas "3 zonas mortas no canto superior direito" e "Ecrã não apaga em chamada"
    Quando confirmo
    Então é criado o diagnóstico com source "qr", phase "pre" e catalogVersion 1
    E activeDiagnostics.pre da WO aponta para o novo diagnóstico
    E a sessão de teste #1 passa a "Importada" e liga ao diagnóstico

  Cenário: QR-02 — relatório de uma sessão já fechada
    Dado que a sessão de teste #1 da WO-0042 já foi importada
    Quando leio um relatório diferente com o mesmo token
    Então a app avisa "Esta sessão já está fechada"
    E propõe "Anexar como nova sessão da WO-0042"
    E ao confirmar cria a sessão #2 já importada

  Cenário: QR-03 — relatório em várias partes
    Dado um relatório dividido em 3 QR com o mesmo sessionId
    Quando leio a parte 2 e depois a parte 1
    Então a app mostra "2/3 lidos" e pede a parte 3
    Quando leio a parte 3
    Então o relatório é reconstruído pela ordem das partes e validado

  Esquema do Cenário: QR-04 a QR-07 — rejeições
    Quando leio um QR <caso>
    Então a importação é recusada com a mensagem "<mensagem>"
    E nada é escrito no Firestore

    Exemplos:
      | caso                                               | mensagem                                     |
      | sem o prefixo CT1                                  | Não é um relatório Castro's Test             |
      | com o CRC32 alterado                               | Leitura corrompida, repetir                  |
      | cujo JSON tem um campo desconhecido "imei"         | Relatório inválido                           |
      | com um índice de teste 40 num catálogo de 35 testes | Relatório inválido                          |

  Cenário: QR-08 — catálogo de versão desconhecida
    Dado um relatório com catalogVersion 7
    E a cache local só conhece as versões 1 a 6
    Quando leio o QR
    Então a app tenta obter a versão 7 do Firestore
    E, sem rede, mostra "Catálogo v7 desconhecido — liga-te à internet para importar"

  Cenário: QR-09 — nova versão da mesma fase não substitui
    Dado que a WO-0042 já tem um diagnóstico pré importado às 10:00
    Quando importo outro relatório pré às 10:30
    Então ficam 2 versões de diagnóstico pré
    E a versão das 10:30 passa a ser a ativa
    E a versão das 10:00 continua visível no histórico

  Cenário: QR-10 — o mesmo QR duas vezes
    Dado que importei um relatório na WO-0042
    Quando leio exatamente o mesmo QR outra vez
    Então a app mostra "Este relatório já foi importado nesta WO"
    E não é criada uma nova versão

  Cenário: QR-11 — comparação pré/pós
    Dado o diagnóstico pré com Grelha de toque "Falhou", Proximidade "Falhou" e Câmara traseira "Passou"
    E o diagnóstico pós com Grelha de toque "Passou", Proximidade "Passou" e Câmara traseira "Falhou"
    Quando abro "Comparar pré/pós"
    Então Grelha de toque e Proximidade aparecem a verde como "melhorou"
    E Câmara traseira aparece a vermelho como "piorou"
    E o resumo mostra "2 melhorias · 1 regressão"

  Cenário: QR-12 — notas tratadas como texto
    Dado um relatório cuja nota contém "<b>teste</b>"
    Quando o importo e o vejo na app, no Hub e no PDF
    Então a nota aparece literalmente como "<b>teste</b>", sem formatação

  Cenário: QR-13 — relatório de cancelamento
    Dado a sessão de teste #2 aberta na WO-0042
    Quando leio um QR com "x":{"rc":2,"rt":"Bateria a 1%, desligou-se"}
    Então a pré-visualização mostra "Sessão cancelada no teste · Equipamento desligou ou ficou sem bateria"
    E ao confirmar a sessão #2 passa a "Cancelada no teste" com o motivo
    E o diagnóstico fica guardado com outcome "cancelled"
    E activeDiagnostics da WO não muda

  Cenário: QR-14 — cancelar uma sessão na Tech
    Dado a sessão de teste #3 aberta na WO-0042
    Quando escolho "Cancelar sessão" sem motivo
    Então a app não deixa confirmar
    Quando escolho o motivo "Relatório não lido" e confirmo
    Então a sessão #3 passa a "Cancelada na Tech" com o motivo
    E fica uma entrada na auditoria

  Cenário: QR-15 — sessão esquecida
    Dado a sessão de teste #4 aberta ontem às 10:00
    Quando são 10:00 de hoje
    Então aparece o alerta "Sessão de teste por fechar · WO-0042 #4"

  Cenário: QR-16 — várias sessões na mesma WO
    Dado a WO-0042 com a sessão #1 pré importada e a sessão #2 cancelada no teste
    Quando abro a sessão #3 com a fase "pós" e importo o relatório
    Então o histórico mostra #1 Importada, #2 Cancelada no teste, #3 Importada
    E a comparação pré/pós usa as sessões #1 e #3
```

## Funcionalidade: Código de desbloqueio do equipamento

```gherkin
# language: pt
Funcionalidade: Guardar o código de desbloqueio para as próximas intervenções
  Como dono
  Quero guardar o PIN, a palavra-passe ou o padrão no equipamento
  Para o ter à mão sem o deixar visível

  Contexto:
    Dado o equipamento "Marca A · Modelo X1" do cliente "Cliente A"

  Cenário: COD-01 — guardar na receção
    Quando abro a WO-0042 para este equipamento e guardo o PIN "482915"
    Então o equipamento fica com o código do tipo "pin"
    E o cartão do equipamento mostra "Código: ••••••"

  Cenário: COD-02 — mostrar e ocultar
    Quando toco em "Mostrar"
    Então vejo "482915"
    E não há botão de copiar
    Quando saio do ecrã e volto
    Então o código está outra vez escondido

  Cenário: COD-03 — reutilizar na intervenção seguinte
    Dado que a WO-0042 foi entregue há 3 meses
    Quando abro a WO-0057 para o mesmo equipamento
    Então a receção mostra "Código 482915 · Ainda é este?" com a data "guardado a 01/12 (WO-0042)"
    E ao responder "Sim" o código fica confirmado na WO-0057

  Cenário: COD-04 — padrão
    Quando escolho o tipo "Padrão" e desenho 1-5-9-6
    E mais tarde toco em "Mostrar"
    Então vejo o padrão desenhado na grelha 3 × 3
    E numa nova WO deste equipamento a pergunta "Ainda é este?" mostra o desenho em vez do texto

  Cenário: COD-05 — nunca nos documentos
    Quando gero o recibo de entrada
    Então o PDF diz "Código de desbloqueio fornecido: Sim"
    E não contém o código

  Cenário: COD-06 — não é apagado sozinho
    Dado que a WO-0042 foi entregue há 1 ano
    Então o código continua guardado no equipamento

  Cenário: COD-07 — apagar
    Quando toco em "Apagar código" e confirmo
    Então o equipamento deixa de ter código
```

## Funcionalidade: Encomendas de peças

```gherkin
# language: pt
Funcionalidade: Acompanhar as encomendas das peças da WO
  Como dono
  Quero ver o estado de cada peça e que a WO avance sozinha quando chegam todas
  Para saber sempre o que falta e quando começa a garantia do fornecedor

  Contexto:
    Dado a WO-0042 com o orçamento aprovado com "Ecrã" e "Bateria", ambos a comprar ao "Fornecedor A" (garantia de 12 meses)

  Cenário: ENC-01 — orçamento aprovado com peças a comprar
    Então as duas peças ficam "Pendente de compra"
    E a WO fica "Aguarda Peças"

  Cenário: ENC-02 — encomendar e rececionar
    Quando marco o "Ecrã" como "Encomendada" a 25/11 com o tracking "RR123456789PT"
    E marco a "Bateria" como "Encomendada"
    E receciono o "Ecrã" a 28/11
    Então o "Ecrã" fica "Rececionada" com garantia até 28/11/2027
    E a WO continua "Aguarda Peças"

  Cenário: ENC-03 — a última peça faz a WO avançar
    Quando receciono a "Bateria" a 30/11
    Então a WO passa sozinha para "Aguarda Reparação"
    E o histórico diz "Todas as peças rececionadas"

  Cenário: ENC-04 — encomenda atrasada
    Dado a "Bateria" encomendada a 01/11 sem data prevista
    Quando são 15/11 e ainda não foi rececionada
    Então a WO-0042 mostra "encomenda atrasada" na Bancada e na ficha
    E aparece com o filtro "Encomendas atrasadas"

  Cenário: ENC-05 — compra que a Finance já confirmou
    Dado o "Ecrã" comprado por 40,00 € e já confirmado na Finance
    Quando corrijo o custo para 42,00 €
    Então a Finance recebe um estorno de 40,00 € e uma compra nova de 42,00 €, ambos por confirmar
    E sem rede a app recusa a correção e pede ligação

  Cenário: ENC-06 — anular uma encomenda que a Finance ainda não tratou
    Quando anulo a encomenda da "Bateria"
    Então a "Bateria" volta a "Pendente de compra" com o custo do orçamento
    E o aviso sai dos pendentes da Finance

  Cenário: ENC-07 — comprada ao balcão e já paga
    Quando registo o "Ecrã" com "Já a tenho comigo" e "Já estava paga: não avisar"
    Então o "Ecrã" fica "Rececionada" hoje e conta no custo da reparação
    E a Finance não recebe nenhum aviso

  Cenário: ENC-08 — sem rede
    Dado o telemóvel sem rede
    Quando encomendo as duas peças, corrijo o custo do "Ecrã" e receciono-o
    E a rede volta
    Então cada compra chega uma só vez à Finance, com o custo corrigido

  Cenário: ENC-09 — dois telemóveis compram a mesma peça
    Dado que os dois registaram a compra do "Ecrã", um deles sem rede
    Quando a rede volta
    Então fica inteira a última compra a chegar, sem misturar o custo de uma com o fornecedor da outra

  Cenário: ENC-10 — orçamento novo com uma peça já encomendada
    Dado o "Ecrã" já encomendado
    Quando o cliente aprova um orçamento novo sem o "Ecrã"
    Então o "Ecrã" continua na reparação como custo que não é cobrado
    E não impede a WO de avançar quando chega a "Bateria"

  Cenário: ENC-11 — peça fora do orçamento
    Quando adiciono um "Conector de carga" de 5,00 € durante a reparação
    Então o preço ao cliente não muda e o lucro previsto baixa 5,00 €

  Cenário: ENC-12 — instalada ao ficar pronta
    Dado as duas peças "Rececionada"
    Quando marco a WO como "Pronta"
    Então as duas ficam "Instalada" hoje
    E "Desfazer" volta a pô-las "Rececionada"
```

## Funcionalidade: Garantias

```gherkin
# language: pt
Funcionalidade: Processos de garantia com código, vídeo, RMA e tracking
  Como dono
  Quero confirmar o código ao reabrir em garantia e registar todo o RMA com o fornecedor
  Para verificar a anomalia, provar o defeito e saber o que gastei e recuperei

  Cenário: GAR-01 — garantia mostra o código guardado
    Dado a WO-0042 entregue dentro da garantia e o equipamento com o PIN "482915" guardado
    Quando passo a WO a "Em Garantia"
    Então a app pergunta "É necessário o código de desbloqueio para verificar a anomalia?"
    E ao responder "Sim" mostra "Código 482915 · Ainda é este?"

  Cenário: GAR-02 — garantia sem código guardado
    Dado um equipamento sem código guardado
    Quando passo a WO a "Em Garantia" e respondo "Sim"
    Então a app pede o código
    Mas se responder "Não", fica registado no histórico da WO que o código não foi necessário

  Cenário: GAR-11 — nova entrega sem peça substituída
    Dado a WO-0042 entregue a 20/11/2026 com 90 dias, garantia até 18/02/2027, e "Em Garantia" desde 10/01/2027
    Quando a entrego outra vez a 15/01/2027 e respondo "Não" a "Foi substituída alguma peça?"
    Então a garantia continua até 18/02/2027
    E a data da primeira entrega e o valor final não mudam

  Cenário: GAR-12 — nova entrega com peça substituída
    Dado a mesma WO-0042
    Quando a entrego outra vez a 15/01/2027 e respondo "Sim"
    Então a garantia recomeça e vai até 15/04/2027

  Cenário: GAR-13 — fora do prazo
    Dado a WO-0042 com a garantia terminada ontem
    Quando toco em "Voltou em garantia"
    Então a app diz quando terminou e só avança se eu aceitar

  Cenário: GAR-03 — reclamação exige vídeo
    Dado o "Ecrã" da WO-0042 do "Fornecedor A" rececionado a 10/01/2026
    Quando abro "Reclamação ao fornecedor" a 01/12/2026 sem anexar vídeo
    Então o botão "Guardar" está bloqueado com "Anexe o vídeo enviado ao fornecedor"

  Cenário: GAR-04 — RMA, envio e tracking
    Dado a reclamação do "Ecrã" com o vídeo anexado
    Quando registo o RMA "RMA-0815" aberto a 01/12
    E registo o envio a 02/12 por "Correio registado" com o tracking "RR987654321PT" e portes de 4,50 €
    Então a reclamação fica "Peça enviada" com o tracking visível
    E é criado um movimento pendente de saída de 4,50 € na castros-finance

  Cenário: GAR-05 — avaria confirmada e reembolso dos portes
    Dado a reclamação "Peça enviada" do "Ecrã" ao "Fornecedor A" (limite de reembolso dos portes 5,00 €)
    Quando registo "Avaria confirmada · substituição" a 12/12
    Então a app pergunta "O fornecedor reembolsa os portes?" e propõe 4,50 €
    E ao marcar "Recebido" a 15/12 o custo de garantia desta reclamação fica 0,00 €

  Cenário: GAR-06 — limite do fornecedor
    Dado uma reclamação ao "Fornecedor B" (limite 3,00 €) com portes de 4,50 € e "Avaria confirmada · reembolso" de 38,50 €
    Quando confirmo o reembolso dos portes
    Então o valor aceite é 3,00 €
    E nada conta como recuperado enquanto não marcar "Recebido"
    E depois de receber os dois a reclamação recupera 37,00 € no total

  Cenário: GAR-07 — avaria não confirmada
    Quando registo "Avaria não confirmada"
    Então a app não pergunta pelo reembolso dos portes
    E os 4,50 € de portes ficam como custo de garantia

  Cenário: GAR-08 — exceção dentro de 30 dias
    Dado uma peça do "Fornecedor B" com garantia até 29/01/2026
    Quando abro a reclamação a 20/02/2026
    Então a app mostra "Garantia expirada há 22 dias. Começa como pedido de exceção."
    E a reclamação fica "Exceção pedida" até registar a decisão do fornecedor

  Cenário: GAR-09 — muito depois do fim da garantia
    Quando abro a reclamação a 05/03/2026
    Então a app mostra "Garantia expirada há 35 dias: recusa provável"
    E deixa criar a reclamação como "Exceção pedida"

  Cenário: GAR-10 — vídeo grande sem rede
    Dado que gravei um vídeo de 150 MB sem rede
    Então a reclamação mostra "À espera de Wi-Fi" e já posso partilhar o vídeo com o fornecedor
    Quando o telemóvel se liga ao Wi-Fi
    Então o vídeo é enviado para a pasta da WO no Drive
    E, se a rede falhar a meio, continua de onde parou

  Cenário: GAR-14 — peça de substituição na reparação
    Dado a reclamação do "Ecrã" com "Avaria confirmada · substituição"
    Quando registo "Peça chegou" e escolho "Usar nesta reparação"
    Então a WO ganha uma peça a custo 0,00 € com a sua própria garantia
    E o estado e o preço da WO não mudam

  Cenário: GAR-15 — peça de substituição para o stock
    Dado que a WO-0042 já foi entregue
    Quando registo "Peça chegou"
    Então a app propõe "Guardar no stock"
    E o custo médio não muda, e a próxima WO que a usar conta 0,00 €

  Cenário: GAR-16 — peça do stock com defeito
    Dado uma peça tirada do stock
    Quando abro a reclamação, escolho o "Fornecedor B" e não indico o dia da compra
    Então a app mostra "Sem garantia registada" e começa como "Exceção pedida"
    Quando indico o dia da compra
    Então a garantia conta a partir desse dia

  Cenário: GAR-17 — o fornecedor decide só com o vídeo
    Dado uma reclamação em "RMA aberto" sem envio
    Quando registo "Avaria confirmada · reembolso" de 38,50 €
    Então a app não pergunta pelos portes
    E a Finance só recebe o aviso quando marco "Recebido"

  Cenário: GAR-18 — corrigir o que a Finance já confirmou
    Dado os portes de 4,50 € já confirmados na castros-finance
    Quando os corrijo para 3,90 €
    Então a Finance recebe um estorno de 4,50 € e um movimento de 3,90 €

  Cenário: GAR-19 — limites dos vídeos
    Quando escolho um vídeo com mais de 200 MB, ou o 6.º da mesma WO
    Então a app recusa-o e diz porquê

  Cenário: GAR-20 — reclamação parada
    Dado uma reclamação por resolver sem passos há 14 dias
    Então o Hoje mostra-a e às 09:00 chega "WO-0042 com reclamação parada há 14 dias"
    E tocar abre a reclamação

  Cenário: GAR-21 — dois telemóveis
    Dado a mesma peça de substituição guardada no stock em dois telemóveis sem rede
    Quando os dois voltam a ter rede
    Então o stock só aumenta uma unidade
    E o segundo telemóvel avisa que não gravou
```

## Funcionalidade: Recomendações

```gherkin
# language: pt
Funcionalidade: Registar quem recomendou cada cliente
  Como dono
  Quero saber quem me recomenda
  Para ter estatísticas e retribuir a quem me traz mais clientes

  Cenário: REF-01 — cliente novo recomendado por um cliente
    Dado o cliente "Cliente A" com 1 recomendação
    Quando crio o cliente "Cliente C" e respondo que foi recomendado por "Cliente A"
    Então "Cliente A" passa a ter 2 recomendações

  Cenário: REF-02 — outra pessoa ou canal
    Quando crio um cliente e escolho "Outra pessoa" com o nome "Pessoa X"
    Então a ficha mostra "Recomendado por: Pessoa X (não é cliente)"

  Cenário: REF-03 — o cliente lembra-se mais tarde
    Dado o "Cliente F" registado com "Não sabe"
    Quando altero "Recomendado por" para "Cliente A"
    Então "Cliente A" passa a ter 3 recomendações
    E o histórico da ficha regista a alteração

  Cenário: REF-04 — não pode recomendar-se a si próprio
    Quando tento escolher o próprio cliente como recomendador
    Então a app não deixa

  Cenário: REF-05 — ranking e agradecimento
    Quando abro "Recomendações"
    Então "Cliente A" aparece em primeiro com 2 clientes, 3 WOs entregues e 260,00 €
    E a percentagem de boca a boca é 83,3%
    Quando registo um agradecimento "desconto de 10 € na próxima reparação" ao "Cliente A"
    Então a ficha do "Cliente A" mostra o agradecimento com a data
```

## Funcionalidade: Clientes e equipamentos

```gherkin
# language: pt
Funcionalidade: Registar clientes e equipamentos
  Como dono
  Quero encontrar ou criar um cliente em segundos, mesmo sem rede
  Para a receção ser rápida e sem repetidos

  Cenário: CLI-01 — telefone de Portugal e de outro país
    Quando crio o "Cliente A" com o telefone "910 000 001"
    Então fica guardado "+351910000001"
    E a ficha mostra "WhatsApp" e "Ligar"
    Quando crio o "Cliente B" com o telefone "600 000 001"
    Então a app pede o indicativo do país e não guarda

  Cenário: CLI-02 — cliente repetido
    Dado o "Cliente A" com o telefone "+351910000001"
    Quando crio outro cliente com o telefone "910000001"
    Então aparece "Já existe: Cliente A", com "Abrir" e "Criar na mesma"
    Quando toco em "Abrir"
    Então vejo a ficha do "Cliente A" e nada foi criado

  Cenário: CLI-03 — pesquisa
    Dado o cliente "João A" com o telefone "+351910000001"
    Então as pesquisas "joao" e "910 000" encontram-no

  Cenário: CLI-04 — sem rede
    Dado que estou em modo de avião
    Quando crio um cliente e um equipamento e fecho a app
    E a rede volta e abro a app
    Então os dois estão no servidor, uma só vez

  Cenário: CLI-05 — eliminar
    Dado que o "Cliente A" recomendou o "Cliente B"
    Quando tento eliminar o "Cliente A"
    Então a app recusa e explica porquê
    Quando elimino o "Cliente B", que nunca teve WO, e confirmo
    Então o cliente e os equipamentos dele desaparecem de todos os aparelhos
    E o registo de alterações não tem o nome dele
    Quando estou sem rede
    Então nenhum cliente nem equipamento pode ser eliminado
```

## Funcionalidade: Ordens de reparação

```gherkin
# language: pt
Funcionalidade: Receber, reparar e entregar um equipamento
  Como dono
  Quero criar a WO ao pé do cliente e segui-la até à entrega, mesmo sem rede
  Para saber sempre o que falta fazer

  Cenário: REP-01 — receção completa
    Quando crio na mesma receção o "Cliente A", o equipamento "Marca A X10", o PIN e o problema "Não carrega"
    Então o cliente, o equipamento e a WO ficam gravados juntos, em "Receção"
    E a garantia da reparação fica ligada, com 90 dias

  Cenário: REP-02 — desistir a meio
    Dado que preenchi um cliente novo e um equipamento novo
    Quando volto atrás e confirmo "Desistir"
    Então nada ficou gravado

  Cenário: REP-03 — duas WO sem rede
    Dado que estou em modo de avião e a próxima WO é a WO-0120
    Quando crio duas WO e fecho a app
    Então as duas têm um número "WO-TMP-XXXX"
    Quando a rede volta e abro a app
    Então passam a WO-0120 e WO-0121, uma só vez, e nunca mais mudam

  Cenário: REP-04 — vários aparelhos a numerar
    Dado 10 WO sem número e três aparelhos ligados ao mesmo tempo
    Então as 10 recebem números seguidos, sem repetidos nem saltos

  Cenário: REP-05 — da receção à entrega
    Quando passo a WO de "Receção" a "Pronta"
    Então a app pede a resolução
    Quando a entrego por 82 €
    Então a app recusa, porque não é múltiplo de 5 €
    Quando a entrego por 70 €
    Então fica "Entregue", com a garantia a contar de hoje

  Cenário: REP-06 — recuar e desfazer
    Quando passo a WO a "Em Diagnóstico" e toco em "Desfazer"
    Então volta a "Receção" e o histórico não tem essa mudança
    Quando recuo de "Em Reparação" a "Aguarda Reparação"
    Então a app pede o motivo, que fica no histórico

  Cenário: REP-07 — cancelar e reabrir
    Quando concluo uma WO em "Aguarda Peças" como cancelada, com o motivo "Peça indisponível"
    Então fica "Concluída", sem nada a cobrar
    Quando toco em "Reabrir"
    Então volta a "Aguarda Peças"

  Cenário: REP-08 — eliminar uma WO criada por engano
    Dado a WO-0121 em "Receção"
    Quando a elimino sem rede
    Então a app recusa e explica porquê
    Quando a elimino com rede e confirmo
    Então desaparece de todos os aparelhos e a WO seguinte é a WO-0122
    E depois de "Receção" já não há "Eliminar"

  Cenário: REP-09 — o mesmo estado mudado em dois aparelhos
    Dado um telemóvel sem rede e outro com rede, na mesma WO
    Quando cada um a passa a um estado diferente e a rede volta
    Então o histórico tem as duas mudanças e vale a última a chegar ao servidor

  Cenário: REP-10 — avisos da Bancada
    Dado uma WO em "Aguarda Reparação" há 14 dias e outra "Pronta" há 7
    Então a Bancada mostra "parada há 14 dias" e "pronta há 7 dias"
```

## Funcionalidade: Pagamentos

```gherkin
# language: pt
Funcionalidade: Registar o que o cliente paga
  Como dono
  Quero registar sinais, pagamentos e reembolsos, mesmo sem rede
  Para saber o que falta receber e manter certo o saldo da minha conta na Finance

  Contexto:
    Dado que Numerário entra em "Numerário", e MB Way e Transferência em "Conta à ordem"

  Cenário: PAG-01 — sinal antes do orçamento
    Dado uma WO em "Receção", sem valor
    Quando registo um sinal de 20,00 € por MB Way
    Então a WO mostra "Sinal recebido" e 20,00 € recebidos
    E quando o orçamento de 40 € é aprovado, "Falta receber" passa a 20,00 €

  Cenário: PAG-02 — pagar o resto na entrega
    Dado uma WO "Pronta" de 70 € com um sinal de 20,00 €
    Quando a entrego
    Então a app abre logo o registo do pagamento, com 50,00 € preenchidos
    E se escolher "Agora não", a Bancada mostra "por pagar"

  Cenário: PAG-03 — pagamento a mais
    Dado uma WO entregue de 70 € com 25,00 € recebidos
    Quando registo 50,00 €
    Então a app avisa que são 5,00 € a mais e deixa gravar
    E a WO fica "Pago" e o lucro não muda

  Cenário: PAG-04 — reembolso maior do que o recebido
    Dado uma WO com 75,00 € recebidos
    Quando registo um reembolso de 80,00 €
    Então a app recusa-o

  Cenário: PAG-05 — cancelar com sinal
    Dado uma WO com um sinal de 50,00 €
    Quando a concluo como cancelada
    Então a app propõe o reembolso de 50,00 €
    E se o deixar para depois, a WO fica "Sinal por devolver" até o registar

  Cenário: PAG-06 — sem rede
    Dado que o telemóvel está sem rede
    Quando crio uma WO, registo um sinal e fecho a app
    Então, com a rede de volta, a WO, o sinal e o aviso para a Finance chegam uma só vez
    E o aviso passa a mostrar o número final da WO

  Cenário: PAG-07 — corrigir depois de a Finance confirmar
    Dado um sinal de 20,00 € já confirmado na Finance
    Quando o corrijo para 25,00 €
    Então a Finance recebe um estorno de 20,00 € e um movimento novo de 25,00 €
    E sem rede a app recusa a correção e explica porquê

  Cenário: PAG-08 — a Finance confirmou entretanto
    Dado que corrigi sem rede um sinal que ainda estava por confirmar
    E que a Finance o confirmou antes de o telemóvel voltar a ter rede
    Quando a rede volta
    Então a correção é recusada inteira, o sinal fica com o valor confirmado e a app avisa

  Cenário: PAG-09 — dois telemóveis
    Dado dois telemóveis, um deles sem rede
    Quando cada um regista um pagamento diferente na mesma WO
    Então ficam os dois
    E o mesmo pagamento corrigido nos dois conta uma só vez, com o valor que chegar em último

  Cenário: PAG-10 — anular
    Quando anulo um pagamento de 50,00 € que a Finance ainda não confirmou
    Então ele fica riscado na lista, deixa de contar e o aviso passa a ignorado
    E uma WO com movimentos por anular não pode ser eliminada

  Cenário: PAG-11 — lucro só para mim
    Dado uma WO entregue por 70 €, com 41,00 € de peças
    Então o lucro de 29,00 € aparece só dentro de "Só para si"
    E as mensagens ao cliente dizem só o que falta pagar

  Cenário: PAG-12 — origens de dinheiro
    Quando crio a origem "Conta B" e a escolho para o MB Way
    Então os pagamentos seguintes por MB Way entram na "Conta B" e os anteriores não mudam
    E uma origem já usada pode mudar de nome, mas não pode ser removida
```

## Funcionalidade: Consumíveis e ferramentas

```gherkin
# language: pt
Funcionalidade: Registar o que gasto fora das reparações
  Como dono
  Quero registar cola, estanho e ferramentas
  Para o lucro do mês ser verdadeiro e saber que ferramentas tenho

  Cenário: GAS-01 — registar um consumível
    Quando registo "Fita dupla face", 2 unidades, total 2,94 €, comprada a 2026-03-15 na "Loja A", com "Numerário"
    Então março de 2026 mostra 2,94 € em consumíveis
    E a Finance recebe um aviso "Consumíveis · compra" de 2,94 €, sem a descrição
    E nenhuma WO muda

  Cenário: GAS-02 — já estava paga
    Quando registo uma ferramenta de 25,00 € com "Já estava paga: não avisar"
    Então conta no lucro do mês
    E a Finance não recebe aviso

  Cenário: GAS-03 — corrigir antes de a Finance confirmar
    Dado um gasto de 5,00 € com o aviso por confirmar
    Quando mudo o total para 6,50 €
    Então o mesmo aviso passa a 6,50 €

  Cenário: GAS-04 — corrigir ou apagar depois de confirmado
    Dado um gasto de 5,00 € que a Finance já confirmou
    Quando mudo o total para 6,50 €
    Então a Finance recebe um estorno de 5,00 € e um aviso novo de 6,50 €
    E sem rede a correção é recusada inteira

  Cenário: GAS-05 — dois telemóveis
    Dado que abri um gasto e, entretanto, outro telemóvel o corrigiu
    Quando guardo a minha correção
    Então a app diz que o gasto mudou e não grava nada

  Cenário: GAS-06 — procurar
    Dados gastos em vários meses
    Quando procuro "estanho"
    Então aparecem os de todos os meses, e os totais do mês ficam escondidos

  Cenário: GAS-07 — garantia de uma ferramenta
    Dada uma ferramenta com garantia até 2028-03-10
    Então o registo mostra "Garantia até 10/03/2028"
    E no dia 2028-03-11 mostra que a garantia acabou

  Cenário: GAS-08 — já não a tenho
    Quando marco uma ferramenta como "Avariada" em "Já não a tenho"
    Então passa para "Já não tenho" no registo
    E o gasto e o lucro do mês ficam iguais
    E posso voltar atrás
```

## Funcionalidade: Lucro do mês

```gherkin
# language: pt
Funcionalidade: Saber quanto ganhei em cada mês
  Como dono
  Quero ver o lucro por mês e por ano, com as contas à vista
  Para saber se o hobby compensa

  Cenário: LUC-01 — contas do mês
    Dado o mês de março de 2026 de "tech-profit.json"
    Então a faturação é 255,00 €, as peças 133,19 €, as canceladas 12,00 € e os consumíveis e ferramentas 2,94 €
    E o lucro é 106,87 € e o lucro médio por reparação 40,60 €

  Cenário: LUC-02 — conta no mês da entrega
    Dada uma WO recebida em outubro e entregue em novembro, ainda por pagar
    Então conta inteira em novembro
    E se corrigir a data da entrega para outubro passa a contar em outubro

  Cenário: LUC-03 — peça comprada em garantia
    Dada uma WO entregue em novembro que voltou em garantia, com uma peça nova de 15,00 €
    Então novembro não muda
    E os 15,00 € contam em "Garantias" no mês em que a voltar a entregar

  Cenário: LUC-04 — cancelada com peças por decidir
    Dada uma WO cancelada com peças compradas e o destino por decidir
    Então o mês da conclusão conta o custo todo e avisa que o valor pode mudar
    E ao devolver as peças o prejuízo baixa no mesmo mês

  Cenário: LUC-05 — do total às reparações
    Quando toco numa reparação da lista
    Então abre a WO
    E "Ver consumíveis e ferramentas" abre os gastos desse mês

  Cenário: LUC-06 — ano
    Quando escolho "Ano"
    Então vejo os mesmos totais e uma linha por cada mês com movimento
    E tocar num mês abre-o

  Cenário: LUC-07 — só para mim
    Então nem custos, nem margens, nem lucro aparecem nas mensagens ao cliente
```

## Funcionalidade: Fotografias da reparação

```gherkin
# language: pt
Funcionalidade: Documentar o estado do equipamento
  Como dono
  Quero guardar fotografias de cada reparação no meu Google Drive
  Para provar o estado do equipamento à entrada e à saída

  Cenário: FOT-01 — fotografias na receção
    Dado que acabei de criar a "WO-0042"
    Quando carrego em "Adicionar fotografias" e tiro duas seguidas com a câmara
    Então aparecem duas miniaturas do tipo "Entrada/Danos"
    E os ficheiros ficam em "castro's labs/Tech/WO/WO-0042"
    E têm no máximo 1600 px e nenhuma localização

  Cenário: FOT-02 — sem rede e com número provisório
    Dado que estou em modo de avião e criei a "WO-TMP-7F3A"
    Quando adiciono uma fotografia
    Então vejo a miniatura com "por enviar"
    Quando a rede volta e a WO passa a "WO-0043"
    Então a fotografia segue para a pasta "WO-0043"
    E nunca existe uma pasta "WO-TMP-7F3A"

  Cenário: FOT-03 — limite de 20
    Dada uma WO com 19 fotografias
    Quando escolho três da galeria
    Então só a primeira é adicionada
    E a app diz que o máximo são 20 por reparação

  Cenário: FOT-04 — o Android fecha a app com a câmara aberta
    Quando a app é fechada enquanto tiro uma fotografia do tipo "Durante"
    E volto a abri-la
    Então a fotografia está na WO, com o tipo "Durante"

  Cenário: FOT-05 — apagar
    Dada uma fotografia já enviada
    Quando a apago
    Então sai da WO e vai para o lixo do Google Drive

  Cenário: FOT-06 — o envio falha
    Dado que o Google Drive está cheio
    Quando as tentativas se esgotam
    Então o "Hoje" mostra "1 ficheiro não foi enviado"
    E em "Ficheiros por enviar" posso "Repetir" ou "Descartar"

  Cenário: FOT-07 — fotografia tirada noutro telemóvel
    Quando abro a WO noutro telemóvel com rede
    Então ao abrir a fotografia ela é descarregada do Google Drive
```

## Funcionalidade: Fatura do fornecedor

```gherkin
# language: pt
Funcionalidade: Guardar a fatura de cada compra
  Como dono
  Quero a fatura ligada ao que comprei
  Para a encontrar quando reclamar uma garantia

  Cenário: FAT-01 — uma fatura de várias peças
    Dada a WO-0042 com um ecrã e uma bateria por comprar
    Quando encomendo as duas e fotografo a fatura, com duas páginas
    Então cada peça mostra "Com 1 fatura"
    E há um só PDF com duas páginas em "castro's labs/Tech/WO/WO-0042", sem localização

  Cenário: FAT-02 — juntar mais tarde
    Dadas duas peças do mesmo fornecedor, dia e número de encomenda
    Quando junto a fatura na ficha de uma delas
    Então a app propõe também a outra, e eu confirmo ou tiro

  Cenário: FAT-03 — lote e gasto
    Quando dou entrada de um lote e registo um gasto, cada um com um PDF
    Então ficam em "Tech/Stock/2026" e em "Tech/Consumiveis/2026", sem alterações
    E abrem-se a partir do movimento da entrada e do gasto

  Cenário: FAT-04 — o que não é aceite
    Quando escolho um ficheiro que não é um PDF nem uma imagem, ou um PDF com mais de 5 MB
    Então a app recusa e explica porquê, e a compra pode ser guardada na mesma
    E uma compra com 5 faturas não aceita outra

  Cenário: FAT-05 — sem rede e com número provisório
    Dada a "WO-TMP-7F3A", criada sem rede, com uma peça comprada
    Quando junto a fatura
    Então vejo "Espera pelo número definitivo."
    Quando a WO passa a "WO-0043"
    Então a fatura segue para a pasta "WO-0043"

  Cenário: FAT-06 — anular a compra de uma peça
    Dada uma fatura de duas peças e outra só da primeira
    Quando anulo a compra da primeira
    Então a fatura das duas fica com a segunda
    E a outra vai para o lixo do Google Drive

  Cenário: FAT-07 — eliminar um gasto
    Dado um gasto com fatura
    Quando o elimino e toco em "Desfazer"
    Então a fatura continua lá
    Quando o elimino e deixo passar o "Desfazer"
    Então a fatura vai para o lixo do Google Drive

  Cenário: FAT-08 — desistir do formulário
    Quando junto uma fatura e saio sem guardar a compra
    Então não fica nenhuma cópia no telemóvel nem no Google Drive
```

## Funcionalidade: PDFs para o cliente

```gherkin
# language: pt
Funcionalidade: Entregar um documento ao cliente
  Como dono
  Quero partilhar o comprovativo e o resumo da reparação
  Para o cliente saber o que ficou combinado e o que foi feito

  Cenário: DOC-01 — comprovativo de receção
    Dada a "WO-0042" com um código de desbloqueio guardado na receção
    Quando partilho o "Comprovativo de Receção"
    Então o PDF tem o problema, os danos e as condições
    E diz "Código de desbloqueio fornecido: Sim"
    E não contém o código

  Cenário: DOC-02 — resumo sem dados internos
    Dada uma WO pronta com um ecrã de 46 € que custou 38,50 €, uma película oferecida e um total de 70 €
    Quando crio o "Resumo de Reparação"
    Então mostra o ecrã a 46,00 €, a película como "Oferta · 0,00 €", a mão de obra de 24,00 € e o total de 70,00 €
    E não contém custos, margens, lucro nem o fornecedor

  Cenário: DOC-03 — total abaixo do preço das peças
    Dada uma WO com peças de 46 € e um preço final de 40 €
    Quando crio o resumo
    Então mostra "Desconto" de 6,00 € e o total de 40,00 €

  Cenário: DOC-04 — desatualizado
    Dado um resumo na versão 1
    Quando registo um pagamento
    Então o resumo aparece como "Desatualizado"
    Quando crio a versão 2
    Então o ficheiro chama-se "WO-0042_resumo_v2.pdf"
    E a versão 1 continua no Google Drive

  Cenário: DOC-05 — partilhar outra vez
    Dado um comprovativo que continua atualizado
    Quando o partilho segunda vez
    Então é o mesmo documento, sem versão nova

  Cenário: DOC-06 — comprovativo com número provisório
    Dado que partilhei sem rede o comprovativo da "WO-TMP-7F3A"
    Quando a WO passa a "WO-0043"
    Então é criada a versão 2, com "WO-0043"
    E só essa vai para o Google Drive

  Cenário: DOC-07 — reparação cancelada
    Dada uma WO concluída como cancelada
    Então não é possível criar um resumo

  Cenário: DOC-08 — contacto no cabeçalho
    Dado que escrevi o telefone em Definições → Documentos e deixei o site vazio
    Quando crio um PDF
    Então o cabeçalho tem o telefone e não tem site
    E os PDFs já criados não ficam desatualizados

  Cenário: DOC-09 — eliminar a reparação
    Dada uma WO em "Receção", com fotografias e um comprovativo enviados
    Quando a elimino, com rede
    Então os ficheiros vão para o lixo do Google Drive
    E não fica nenhuma cópia no telemóvel
```

## Funcionalidade: Ecrã Hoje

```gherkin
# language: pt
Funcionalidade: Saber o que tratar hoje
  Como dono
  Quero abrir a app e ver o que está pendente e como vai o mês
  Para não ter de procurar na Bancada

  Cenário: HOJ-01 — o que precisa de atenção
    Dadas 2 WOs prontas, uma delas há 7 dias, e 1 entregue por pagar
    Quando abro a app
    Então a Atenção mostra "2 prontas por levantar", com "1 há 7 dias ou mais", e "1 entregue por pagar"
    E tocar numa linha abre a Bancada só com essas WOs

  Cenário: HOJ-02 — nada pendente
    Dado que nenhuma WO precisa de atenção
    Então a Atenção mostra "Nada pendente"

  Cenário: HOJ-03 — valores escondidos
    Quando abro a app
    Então a faturação, o lucro, o valor por receber e o nome de quem mais recomendou aparecem como "•••"
    E as contagens estão à vista
    Quando toco no olho e depois saio da app
    Então voltam a estar escondidos, também na lista de apps recentes

  Cenário: HOJ-04 — comparação com o mês anterior
    Dado que é dia 27 de dezembro
    Então o mês compara-se com novembro até ao dia 27
    E no último dia do mês compara-se com o mês anterior inteiro

  Cenário: HOJ-05 — resumo da Bancada
    Então cada estado mostra quantas WOs tem e há quantos dias está a mais antiga
    E "Aguarda Reparação" está em destaque
    E tocar num estado abre a Bancada só com esse estado

  Cenário: HOJ-06 — personalizar
    Quando escondo "Atalhos" e ponho "Recomendações" em primeiro
    Então os meus outros telemóveis mostram a mesma ordem
    E a Atenção continua no topo e não se pode esconder

  Cenário: HOJ-07 — recomendações
    Dados 6 clientes novos este mês, 3 deles recomendados
    Então o cartão mostra "6" e "3 vieram recomendados"
    E tocar abre o ranking e as origens dos clientes
```

## Funcionalidade: Avisos

```gherkin
# language: pt
Funcionalidade: Ser avisado com a app fechada
  Como dono
  Quero uma notificação quando uma reparação espera por mim
  Para não me esquecer dela

  Cenário: AVI-01 — às 09:00, só com o número
    Dada a "WO-0042" pronta há 7 dias
    Então às 09:00 o telemóvel mostra "WO-0042 pronta há 7 dias"
    E não mostra o cliente, o equipamento nem valores
    E tocar abre a WO

  Cenário: AVI-02 — repete até resolver
    Dada uma WO entregue e por pagar
    Então o aviso chega na manhã seguinte e depois de 7 em 7 dias
    E quando fica paga desaparece do ecrã e não volta

  Cenário: AVI-03 — um por reparação e por dia
    Dada uma WO parada e com a encomenda atrasada no mesmo dia
    Então recebo só o aviso mais urgente
    E o Hoje mostra os dois assuntos

  Cenário: AVI-04 — mudar os prazos
    Quando mudo "pronta sem ser levantada" para 3 dias em Definições → Avisos
    Então a Bancada, o Hoje e os avisos passam a usar 3 dias
    E só aceita entre 1 e 90

  Cenário: AVI-05 — reiniciar e terminar sessão
    Quando o telemóvel reinicia
    Então os avisos continuam marcados sem abrir a app
    Quando termino sessão
    Então não fica nenhum aviso marcado nem no ecrã
```

## Funcionalidade: Site público

```gherkin
# language: pt
Funcionalidade: Ligar o site público às reparações
  Como dono
  Quero converter pedidos, mostrar o estado e pedir avaliações
  Para o site trabalhar por mim sem expor clientes

  Contexto:
    Dado que a app tem sessão no projeto do site

  Cenário: SITE-01 — converter um pedido em WO
    Dado um pedido do "Cliente A" com o telefone "+351910000001", recomendado por "Cliente B"
    Quando o converto e confirmo a receção
    Então são criados o cliente, o equipamento e a WO com número definitivo
    E a ficha mostra "Recomendado por: Cliente B"
    E o pedido desaparece do "Hoje"

  Cenário: SITE-02 — a rede falha depois de criar a WO
    Dado que a WO foi criada mas o pedido não chegou a ser apagado
    Quando converto o mesmo pedido outra vez
    Então abre a WO que já existe
    E não há cliente nem WO repetidos
    E o pedido é apagado

  Cenário: SITE-03 — o estado chega ao site
    Dada a "WO-0042" em "Em Reparação", de um cliente com telefone e e-mail
    Quando a passo para "Pronta"
    Então os dois documentos públicos passam a "ready"
    E nenhum tem nome, avaria ou preço

  Cenário: SITE-04 — mudanças de estado sem rede
    Dado que estou em modo de avião
    Quando passo a "WO-0042" para "Pronta" e depois para "Entregue"
    E a rede volta
    Então o site mostra "Entregue"

  Cenário: SITE-05 — o cliente muda de telefone
    Quando altero o telefone do cliente para "+351 910 000 002"
    Então a pesquisa com o número novo encontra a reparação
    E a pesquisa com o antigo não encontra nada

  Cenário: SITE-06 — pedir avaliação duas vezes
    Dada uma WO entregue com um convite já enviado
    Quando carrego outra vez em "Pedir avaliação"
    Então é partilhado o mesmo link
```
