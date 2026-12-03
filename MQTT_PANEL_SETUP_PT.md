# MQTT e IoT MQTT Panel

[Português](MQTT_PANEL_SETUP_PT.md) | [English](MQTT_PANEL_SETUP_EN.md)

Este guia liga o Blanky ao broker Mosquitto e configura o telemóvel no IoT MQTT Panel. Todos os comandos recebidos por MQTT passam pelas mesmas regras de segurança dos controlos locais.

## 1. Preparar o broker Mosquitto

No Raspberry Pi:

```bash
sudo apt update
sudo apt install mosquitto mosquitto-clients
sudo systemctl enable --now mosquitto
sudo systemctl status mosquitto
```

Por defeito, o Blanky usa:

| Campo | Valor |
| --- | --- |
| Broker no Raspberry Pi | `localhost` |
| Porta | `1883` |
| Prefixo de tópicos | `blanky` |

No telemóvel, `localhost` não aponta para o Raspberry Pi. Use o endereço IP do Raspberry Pi na rede local, por exemplo `192.168.1.50`, e a porta `1883`.

Pode alterar o endereço do broker, porta e prefixo em `Definições` > `Comunicações e IA`. As alterações MQTT reconectam o serviço automaticamente.

## 2. Tópicos de comando

### Botões de ação

Configure cada um como botão no IoT MQTT Panel. Envie o payload `1`.

| Ação | Tópico |
| --- | --- |
| Iniciar | `blanky/mqtt_start` |
| Parar | `blanky/mqtt_stop` |
| Modo rápido | `blanky/mqtt_mode_fast` |
| Modo ideal | `blanky/mqtt_mode_ideal` |
| Modo manual | `blanky/mqtt_mode_manual` |
| Mudar de modo | `blanky/mqtt_mode_change` |
| Pedir recolha no Tapete 2 | `blanky/mqtt_robot_to_metal` |
| Pedir recolha no Tapete 3 | `blanky/mqtt_robot_to_nonmetal` |

### Interruptores de nível

Configure cada um como switch. O payload `1` liga/avança e `0` desliga/recua.

| Componente | Tópico | `1` | `0` |
| --- | --- | --- | --- |
| Motor 1 | `blanky/mqtt_motor_1` | Ligar | Desligar |
| Motor 2 | `blanky/mqtt_motor_2` | Ligar | Desligar |
| Motor 3 | `blanky/mqtt_motor_3` | Ligar | Desligar |
| Cilindro A | `blanky/mqtt_cyl_a` | Avançar | Recuar |
| Cilindro B | `blanky/mqtt_cyl_b` | Avançar | Recuar |
| Cilindro C | `blanky/mqtt_cyl_c` | Pedir avanço | Ignorado; não pede recuo |
| Cilindro D | `blanky/mqtt_cyl_d` | Pedir avanço | Ignorado; não pede recuo |
| Luz verde | `blanky/mqtt_green` | Ligar | Desligar |
| Luz vermelha | `blanky/mqtt_red` | Ligar | Desligar |

Também são aceites `on`, `true`, `high` e `pulse` para ligar; `off`, `false` e `low` para desligar.
Para C/D, usa um **botão de impulso** com payload `1`, não um switch: o payload `0` é recusado e não provoca recuo. Não uses mensagens MQTT retidas para comandos.

## 3. Sequência segura de utilização

1. Envie `mqtt_start`.
2. Escolha um modo: rápido, ideal ou manual.
3. Para componentes individuais, escolha primeiro o modo manual.
4. Para trocar de modo, envie `mqtt_mode_change` e escolha o novo modo.
5. Use `mqtt_stop` para pedir paragem; a interface só mostrará o estado parado quando o PLC o comunicar.

Se um pedido não cumprir esta sequência, o Blanky publica um evento de rejeição e não envia a ação ao PLC.

## 4. Monitorização no telemóvel

Os seguintes tópicos de estado usam `retain=true`, pelo que mostram o último estado logo que o painel se liga:

```text
blanky/state/start
blanky/state/mode_fast
blanky/state/mode_ideal
blanky/state/mode_manual
blanky/state/mode_change
blanky/state/motor_1 ... blanky/state/motor_3
blanky/state/cyl_a ... blanky/state/cyl_d
blanky/state/light_green
blanky/state/light_red
blanky/state/robot_metal
blanky/state/robot_nonmetal
blanky/state/system_error
```

Estes tópicos legados continuam disponíveis e refletem o estado comunicado pelo PLC, **não** o último pedido. Podem conter `unknown` quando não há confirmação. Cada um tem um tópico paralelo `blanky/state_quality/<chave>` com `confirmed`, `unavailable`, `inconsistent` ou `position_unknown`. Um LED binário deve ser acompanhado de Text Output de qualidade/estado; `unknown` não deve aparecer como `OFF`. Para um painel **apenas de leitura**, usa também `blanky/monitor/*`. Nunca publiques em `monitor/*`.

### Organização recomendada no IoT MQTT Panel

Configure o prefixo do dashboard como `blanky` e introduza apenas o sufixo indicado abaixo no campo Topic, por exemplo `state/start`. Em alternativa, use `blanky/state/start` e marque **Disable dashboard prefix topic**. Não combine o prefixo do dashboard com o caminho completo, ou pode subscrever `blanky/blanky/state/start` por engano.

| Grupo | Widget | Topic (com prefixo `blanky` no dashboard) | Configuração |
| --- | --- | --- | --- |
| Disponibilidade | Multi-State Indicator | `monitor/availability` | `online` = Blanky disponível; `offline` = Blanky indisponível. Widget apenas de subscrição, sem pedido de sincronização. |
| Sistema | LED Indicator | `state/start` | Payload on `1`, off `0`; nome fixo `Sistema`. O LED não altera o nome dinamicamente. |
| Sistema | Text Output | `monitor/pt/system` | Mostra `Iniciado` ou `Parado`; colocar ao lado do LED. |
| Modo atual | Multi-State Indicator | `monitor/mode` | `stopped` = Parado; `choose_mode` = Escolher modo; `fast` = Rápido; `ideal` = Ideal; `manual` = Manual; `changing` = A escolher novo modo. |
| Modo atual | Text Output (alternativa) | `monitor/pt/mode` | Mostra a frase em português, caso o Multi-State não permita rótulos legíveis. |
| Motores | LED Indicator + Text Output | `state/motor_1` + `monitor/pt/motor_1` (também `_2`, `_3`) | `0` = Desligado; `1` = Ligado. |
| Cilindros | Text Output | `monitor/pt/cyl_a` (também `_b`, `_c`, `_d`) | A/B: posição comunicada pelos sensores; C/D: só avanço confirmado ou posição não confirmada. Não configurar C/D como LED de recuo. |
| Luzes | LED Indicator + Text Output | `state/light_green` + `monitor/pt/light_green` (também `light_red`) | `0` = Apagada; `1` = Acesa. |
| Recolha | Text Output | `monitor/pt/robot` | Pedido no Tapete 2/3; não comprova ação de robô físico. |
| Comunicações | Multi-State Indicator | `monitor/opcua` | `connected` / `disconnected`: ligação OPC UA, não confirmação de atuação. |
| Comunicações | Text Output | `monitor/pt/opcua_feedback` | `Ativo` ou `Indisponível`: receção de feedback OPC UA. |
| Percurso entre PLCs | Text Output | `monitor/pt/plc_path` | Indica que falta heartbeat/diagnóstico para comprovar a ligação Maquete → Send&Receive. |
| Erro PLC | Text Output | `monitor/pt/system_error` | `Erro ativo`, `Sem erro ativo` ou `Não confirmado`. |
| Tempos OPC UA | Text Output | `monitor/pt/opcua_write_time`, `monitor/pt/opcua_ack_time` | Última escrita e transição de sinal observada, em ms; o nome legado `ack_time` não representa ACK individual. |
| Último evento: descrição | Text Output | `monitor/pt/last_message` | Descrição do Evento mais recente, venha ele de voz, botão, Text-Bot ou telemóvel. Não é um histórico completo. |
| Último evento: estado | Multi-State Indicator | `monitor/last_event_status` | `none` = Sem eventos; `ok` = Aceite (OK); `rejected` = Recusado (REJECT). Não significa confirmação de atuação pelo PLC. |
| Última etapa | Text Output | `monitor/last_event_stage` | `queued`, `written`, `state_observed`, `timeout` ou erro; distinguir pedido de retorno. |

Os equivalentes em inglês estão em `monitor/en/...`. Os tópicos de saída `monitor/*` são retidos. Use texto, símbolo e posição além da cor; evite usar só vermelho/verde para estados críticos. `monitor/availability` indica a disponibilidade do **processo Blanky no broker**, não o arranque do sistema ou a ligação ao PLC. O valor `offline` é publicado ao sair normalmente e pelo Last Will se a ligação cair inesperadamente; pode haver um pequeno atraso até o broker detetar a perda. Ignore os últimos estados retidos quando a disponibilidade estiver `offline`.

### Atualizar ao abrir o painel

Os tópicos de leitura são atualizados quando o estado muda. Enquanto estiver ligado ao broker, o Blanky também republica os estados, a qualidade do retorno e a posição dos interruptores a cada 10 segundos. Assim, um painel já ligado que tenha perdido uma atualização pode voltar a receber o valor atual sem enviar comandos nem precisar de um botão.

Se quiseres pedir uma atualização imediata, podes criar um **Button** chamado **Atualizar estados**. Configura o tópico `monitor/sync` (ou `blanky/monitor/sync` sem prefixo no dashboard), payload `sync` e **Retain desativado**. É apenas um pedido de leitura; não aciona a maquete.

Se a tua versão disponibilizar **Node Status**, podes usá-lo para pedir os estados atuais ao abrir o dashboard. Com o prefixo `blanky` no dashboard, usa:

| Campo | Valor |
| --- | --- |
| Topic | `monitor/sync` |
| Subscribe Topic | `monitor/availability` |
| Payload sync request | `sync` |
| Payload online / offline | `online` / `offline` |
| Auto sync on load | Ativado |

Mantém **Retain desativado** no pedido, se a app disponibilizar essa opção. Sem prefixo no dashboard, usa `blanky/monitor/sync` e `blanky/monitor/availability`. O Blanky responde nos tópicos existentes: republica `state/*`, `state_quality/*`, textos de estado e saúde. O pedido não aciona nada nem altera o estado; nunca publiques em `monitor/availability` ou em tópicos de comando para sincronizar. Nos painéis de leitura, subscreve `state/*` ou `monitor/*`, não `mqtt_*` (tópicos de comando).

Para sincronizar a posição visual de um interruptor, mantém o tópico de publicação `mqtt_*` com **Retain desativado**. Se o widget permitir um tópico de leitura separado, subscreve `controls/<componente>`: por exemplo, publica para `blanky/mqtt_motor_1` e lê de `blanky/controls/motor_1`. O tópico de leitura mostra o alvo enquanto o pedido está pendente. Se o pedido falhar, volta ao estado conhecido. Os indicadores do processo devem continuar a ler `state/*` e `monitor/*`, que não apresentam o alvo como estado confirmado.

Para C e D, `controls/cyl_c` e `controls/cyl_d` regressam a `0` quando termina a espera pelo retorno, sem enviar um recuo ao PLC. Se o widget tiver um único tópico para envio e leitura, usa um botão momentâneo que publique `1` em `mqtt_cyl_c` ou `mqtt_cyl_d`, em vez de um interruptor de duas posições. A reposição visual não confirma a posição física.

`monitor/last_event_status` é independente do idioma e acompanha `monitor/pt/last_message`. Configure ambos os widgets apenas para subscrição, sem publicar nesses tópicos.

Para diagnóstico avançado, continuam disponíveis:

| Tópico | Conteúdo |
| --- | --- |
| `blanky/events/last_command` | Último comando e origem, em JSON |
| `blanky/events/rejected` | Comando rejeitado e motivo, em JSON |

O cartão `MQTT Telemóvel` na interface Blanky mostra atividade durante 30 segundos depois de receber uma mensagem válida. `events/last_command` contém a última tentativa, mesmo que seja recusada; `events/rejected` não substitui `monitor/pt/last_message` para leitura acessível.

Nos registos do cartão e nos ficheiros CSV e PDF, os pedidos recebidos mostram a hora de chegada ao Blanky e o tempo de tratamento local até ao registo. O IoT MQTT Panel não envia a hora de publicação nestes tópicos, pelo que o tempo de envio pela rede não é medido.

### Text-Bot no telemóvel

O IoT MQTT Panel pode enviar frases completas, e não apenas os códigos dos botões. Acrescente um **Text Input** para cada modo que quiser utilizar:

| Widget | Topic de publicação (com prefixo `blanky` no dashboard) | Funcionamento |
| --- | --- | --- |
| Text Input: Text-Bot Online | `textbot/online` | Interpreta linguagem natural pela IA; se estiver indisponível, tenta o parser Offline. |
| Text Input: Text-Bot Offline | `textbot/offline` | Usa diretamente as variantes locais, sem IA. |
| Text Output: Resposta | `monitor/pt/phone_textbot_response` | Mostra apenas a última resposta aos pedidos de texto do telemóvel. |
| Text Output: Via utilizada | `monitor/pt/phone_textbot_path` | Online, Offline ou fallback Online para Offline. |

Nos Text Input, envie a frase como **texto simples**, sem JSON, `retain` **desativado** e QoS `0`. O modo é escolhido pelo tópico; o idioma de interpretação acompanha o idioma ativo no Blanky. Pode enviar vários pedidos separados por ponto e vírgula, por exemplo `iniciar; modo manual; ligar motor 1`. Uma mensagem retida nunca é executada, mesmo que tenha sido guardada por engano. O limite é de 1000 caracteres por mensagem.

O Text-Bot do telemóvel usa as mesmas regras de segurança, Eventos e TTS do Text-Bot local; a fala sai no Raspberry Pi, **não no altifalante do telemóvel**. Também aceita consultas de estado, por exemplo `como está o sistema?` ou `o MQTT está ligado?`, sem enviar comandos ao PLC. Os Eventos identificam a origem como `TELEMOVEL`, tal como os botões da app. A resposta agregada do telemóvel tem um tópico próprio para não ser substituída por ações de voz ou dos botões. Mantenha o broker protegido: uma frase de ação aceite pode comandar atuadores reais.

## 5. Testar a ligação

No Raspberry Pi, abra dois terminais:

```bash
mosquitto_sub -h localhost -v -t 'blanky/#'
```

Noutro terminal, envie um comando:

```bash
mosquitto_pub -h localhost -t blanky/mqtt_start -m 1
```

Deve ver o comando nos Eventos do Blanky e nos tópicos `blanky/events/last_command` e `blanky/state/*`.
Para observar apenas os novos tópicos de apresentação, use `mosquitto_sub -h localhost -v -t 'blanky/monitor/#'`.
Para testar o Text-Bot do telemóvel sem atuar a máquina: `mosquitto_pub -h localhost -t blanky/textbot/offline -m 'olá'`. Deve surgir uma resposta de pedido não reconhecido em `blanky/monitor/pt/phone_textbot_response` e nos Eventos, sem envio de comando ao PLC. Só depois teste comandos de operação em condições seguras.

## 6. Problemas frequentes

- `MQTT Base` offline: confirme se o serviço Mosquitto está ativo e se o host/porta em Definições correspondem ao broker.
- `MQTT Telemóvel` sem atividade: confirme o IP do Raspberry Pi, o prefixo `blanky` e se o telemóvel está na mesma rede.
- Comando rejeitado: confirme a sequência de segurança e o modo ativo antes de controlar componentes individuais.
- Nenhuma atualização de estado: subscreva `blanky/state/#` e confirme que o prefixo no painel é o mesmo configurado no Blanky.

Para instalações fora de uma rede local controlada, ative autenticação no Mosquitto e proteja o acesso à rede antes de expor a porta MQTT.
