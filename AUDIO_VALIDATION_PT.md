# Validação do áudio coordenado no Raspberry Pi

## Comparar a saída USB sem abrir o Blanky

Fecha o Blanky e executa os testes na pasta do projeto, no terminal da sessão gráfica e com o mesmo utilizador do ensaio com `speaker-test`. O diagnóstico não usa Qt, rede, PLC nem OpenAI. Se não indicares um WAV de fala com 5 a 8 segundos, gera uma amostra local com `espeak-ng`.

```bash
sudo apt install alsa-utils espeak-ng
source venv/bin/activate
python -m tools.diagnose_audio_output --list-devices
python -m tools.diagnose_audio_output --mode compare --alsa-device default 2>&1 | tee /tmp/blanky-audio-saida.log
python -m tools.diagnose_audio_output --mode app --with-mic --listen 2>&1 | tee /tmp/blanky-audio-microfone.log
python -u main.py 2>&1 | tee /tmp/blanky-audio-app.log
```

`compare` executa dez reproduções com a função do Blanky em PortAudio persistente e dez com `aplay -D default`, sem mudar de via em caso de falha. Se o PortAudio não listar uma saída chamada `default`, indica uma saída virtual da lista, por exemplo `--portaudio-device pulse` se existir, ou o respetivo índice. `app` usa a configuração real do Blanky; `--with-mic` abre o microfone antes de cada reprodução, sem guardar áudio. Em `--listen`, indica se ouviste perda de sílabas ou um corte, porque uma duração normal e zero *underflows* não garantem que o adaptador reproduziu tudo.

No Raspberry Pi, a predefinição é `aplay` no PCM ALSA `default`, a 48 kHz, estéreo e S16_LE. O PortAudio usa o dispositivo explícito, a mesma taxa e canais, mantendo a saída aberta entre respostas e libertando-a antes da captura. `BLANKY_AUDIO_OUTPUT_BACKEND=portaudio`, `BLANKY_AUDIO_PORTAUDIO_DEVICE` e `BLANKY_AUDIO_ALSA_DEVICE` permitem escolher outra via ou dispositivo. No fim de cada tentativa, verifica o dispositivo/API, a duração esperada e observada, os *underflows*, a eventual mudança de via e o motivo de cancelamento. No caso de `aplay`, a duração observada é a duração do processo, incluindo o arranque; no PortAudio é estimada a partir do relógio de saída.

Para repetir o caminho antigo (formato de origem e abertura por WAV), usa `python -m tools.diagnose_audio_output --mode legacy`. Para comparar o sinal inicial antes de uma resposta a frio, repete `--mode aplay --repeats 3 --gap-seconds 8` com `--lead-seconds 0.22` e com `--lead-seconds 0.50`. A predefinição no Blanky é 0,50 s, ajustável com `BLANKY_AUDIO_SPEECH_LEAD_SECONDS`. Depois, com a interface, confirma que duas respostas sucessivas não se cortam e que iniciar uma gravação interrompe a anterior, com `cancel_reason=startVoice` no registo. Uma mensagem crítica, silenciar a saída ou fechar a aplicação também podem terminar a fala em curso, com o motivo registado.

## Validação com a interface e a maquete

Esta lista complementa os testes automáticos sem hardware. Faz os testes com a maquete em estado seguro e confirma os comandos no registo de Eventos e no PLC; a fala **não** é prova de posição física.

1. Inicia o Blanky com microfone e saída de áudio. Envia três comandos de botão em menos de um segundo. Confirma que os três Eventos aparecem logo, que o PLC recebe os comandos e que a confirmação falada é agrupada sem repetir estados antigos.
2. Envia `Motor 1 ligado`, seguido imediatamente de `Motor 1 desligado`. Na fala agrupada deve prevalecer o último pedido; ambos os Eventos devem permanecer no registo.
3. Durante uma resposta longa, inicia uma gravação. A fala anterior deve parar antes do beep e da captura; não pode surgir uma resposta antiga depois da gravação. Faz também um pedido por voz durante uma confirmação MQTT.
4. Enquanto uma confirmação está a tocar, envia outra ação pelo IoT MQTT Panel e uma pergunta pelo Text-Bot. A pergunta solicitada tem prioridade; as confirmações operacionais posteriores não devem cortar repetidamente a resposta em curso.
5. Com uma gravação ativa, provoca uma recusa de segurança por botão ou telemóvel. O aviso deve permanecer visível em Eventos e ser falado depois da captura, sem se misturar com confirmações normais.
6. Seleciona outra voz, velocidade e idioma; usa **Repetir resposta** após uma resposta efetivamente iniciada. Confirma que a nova reprodução usa essas definições e o texto no idioma atual. Uma resposta cancelada antes da reprodução não deve tornar-se a última resposta.
7. Simula lentidão na OpenAI/TTS. Verifica que Text-Bot, botões, MQTT e OPC UA continuam a responder e que um WAV tardio não toca depois de uma nova gravação. Consulta o Diagnóstico de áudio para falhas de síntese.
8. Desliga voluntariamente a saída de áudio e volta a ligá-la. A interface e o PLC devem continuar a funcionar; o silêncio voluntário não deve surgir como avaria, e uma nova resposta deve conseguir tocar após a reativação. Se o dispositivo falhar com a saída ativa, o erro deve ficar visível e registado.
9. Desliga e religa o microfone USB. A captura seguinte deve redetetar o dispositivo uma vez. Se falhar, o erro deve ficar no diagnóstico sem bloquear as restantes formas de controlo.
10. Com retorno OPC UA ativo, compara uma confirmação de pedido aceite com a consulta posterior ao estado. A fala não deve anunciar uma posição física apenas por o comando ter sido aceite ou o sinal de receção ter sido visto.
11. Após alguns segundos de silêncio, repete uma resposta falada curta e confirma que a primeira palavra se ouve inteira. Testa a 50% e a 100% com a saída de áudio do laboratório. Envia duas consultas de texto sucessivas e verifica que a primeira resposta não fica cortada pela segunda; um aviso crítico ainda pode interromper a fala.

Configuração opcional (segundos): `BLANKY_AUDIO_GROUP_WINDOW_SECONDS` (predefinição `0.30`, limite `0.05–1.0`) e `BLANKY_AUDIO_GROUP_MAX_WAIT_SECONDS` (predefinição `0.85`, limite `0.10–2.0`). `BLANKY_AUDIO_TTS_CACHE_ENTRIES` limita o número de áudios em memória (predefinição `8`, máximo `16`).
