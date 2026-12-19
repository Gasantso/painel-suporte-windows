# Painel de Suporte Windows

**Versão atual 1.6.0 · 19/12/2026** — Inclui os gráficos de Hardware da 1.5.0, sinal Wi-Fi, consulta administrativa opcional de sessões e atualização local a cada 30 segundos. Veja o histórico no fim desta página. A consulta de outros perfis foi testada com dados simulados.

#### Nota da publicação anterior

**Versão 1.4.1 · 17/12/2026** — Baixe a pasta completa pelo menu **Code → Download ZIP**. As notas junto às instruções originais indicam o que mudou no painel web.

Painel local para consultar o estado de um computador Windows pelo navegador. Reúne informações do sistema, hardware, rede, aplicativos, bateria e atualizações. A consulta inicial é local. Ações que alteram arquivos ou programas exigem confirmação.

## Como iniciar

1. Use Windows 10 ou 11 com PowerShell 7 de 64 bits. Se necessário, [instale o PowerShell 7](https://learn.microsoft.com/pt-br/powershell/scripting/install/installing-powershell-on-windows) antes de abrir o painel.
2. Baixe o ZIP e extraia todo o conteúdo para uma pasta gravável. Mantenha os arquivos juntos.
3. Dê dois cliques em **Iniciar Painel.bat** com uma conta comum. Mantenha o terminal aberto enquanto usa o painel.

O navegador padrão abre automaticamente. O servidor escuta apenas na interface de loopback, em uma porta local escolhida a cada execução. Não compartilhe o endereço de abertura, que inclui uma chave temporária de sessão. Use **Recarregar dados** para consultar o computador novamente.

Para encerrar o servidor, clique em **Encerrar painel** ou pressione **Ctrl+C** no terminal do painel. Fechar a aba por si só mantém o processo ativo.

> **Desde a 1.4.0**, aguarde a conclusão da instalação antes de encerrar. O menu bloqueia o encerramento durante essa operação. Não interrompa o terminal do instalador.

Se a política de execução bloquear o início, confira a mensagem do terminal e siga as regras de administração da máquina. O iniciador não altera essa política.

## O que consultar

| Tela | Informações e limites |
| --- | --- |
| Visão geral | Versão do Windows, instalação, tempo desde a inicialização, espaço livre e tamanho lógico estimado do perfil atual. A Inicialização Rápida pode preservar o tempo ativo. |
| Hardware | Processador, módulos de RAM, vídeo e discos físicos. Expanda a seção de equipamento para ver modelo, placa-mãe e BIOS. |
| Rede | Adaptadores ativos com IP. Os filtros mostram também interfaces sem IP ou inativas. A identificação de VPN é uma estimativa. |
| Aplicativos | Programas registrados para a máquina e a conta atual. Aplicativos portáteis e alguns pacotes da loja podem ficar de fora. |
| Bateria | Carga atual, capacidade de projeto, capacidade de carga plena e perda estimada em Wh. Os valores dependem do firmware. |
| Limpeza | Contagem de arquivos temporários acessíveis e prévia dos candidatos à exclusão. |
| Avançado | Sinais de reinicialização pendente e atualizações para baixar ou instalar segundo o cache local do Windows Update. Esse cache pode estar desatualizado. |

> **Telas atuais.** Impressoras e Segurança entraram na 1.1.0. Desde a 1.3.0, procure as funções de Avançado em Segurança. A consulta online do Windows Update é opcional e separada da contagem local. Os limites de acesso, cobertura do inventário, firmware e Inicialização Rápida continuam válidos.

## Antes de alterar a máquina

**Aplicativos.** O arquivo catalogo.csv vem apenas com o cabeçalho. Para uma comparação local, preencha nome, editor e versão de referência. O aviso de revisão depende desse catálogo. A comparação aceita versões numéricas de dois a quatro componentes.

**Verificar atualizações** consulta a fonte online do WinGet somente quando solicitado. É necessário ter o WinGet disponível e acesso à internet. A lista pode omitir versões desconhecidas ou truncadas. A consulta não instala programas.

> **Busca corrigida na 1.1.0.** A verificação roda em segundo plano, com limite de 90 segundos. Desde a 1.2.1, use o botão Atualizar na coluna Ação. A fonte ainda pode omitir versões.

Para instalar, selecione **Atualizar** no aplicativo desejado e confira o identificador e a versão antes de confirmar. Salve seu trabalho. O instalador pode solicitar permissões, instalar dependências ou fechar aplicativos. A interface pode ficar ocupada até a conclusão. Acompanhe o terminal e faça uma nova consulta depois.

> **Instalação corrigida na 1.4.0.** O painel continua disponível durante a execução do WinGet. Apenas ações conflitantes ficam bloqueadas. A confirmação, as permissões e os possíveis efeitos do instalador continuam válidos. Testamos o fluxo com processos simulados.

**Limpeza.** A contagem inclui subpastas, mas a exclusão se limita aos arquivos .tmp diretamente na raiz temporária padrão do usuário, criados e modificados há mais de sete dias. A pasta deve coincidir com a configuração local esperada. Links, arquivos em uso e itens alterados depois da prévia podem ser ignorados. A prévia expira em dois minutos.

**A limpeza é permanente e não passa pela lixeira.** Revise a quantidade e o tamanho antes de confirmar. O espaço efetivamente liberado pode ser menor que a estimativa.

## Privacidade

A interface mostra dados da máquina em uso. Não publique capturas de tela, relatórios reais, endereços de rede ou registros do terminal. O relatório de bateria é gerado temporariamente em uma pasta de trabalho ao lado da pasta do painel e removido após a leitura. Permissões insuficientes ou provedores indisponíveis podem limitar a coleta.

Para consultar pelo terminal, abra o PowerShell 7 na pasta extraída. O modo sem interface retorna dados locais detalhados. Revise até mesmo o resumo sanitizado antes de compartilhá-lo.

```powershell
# Menu de console
.\Painel.ps1 -Console

# Resumo sanitizado em JSON
.\Painel.ps1 -Relatorio
```

## Histórico de versões

### 1.1.0 · 14/12/2026 · versão local para validação

O texto original acima foi mantido. As notas abaixo registram as mudanças desta versão.

- **Corrigido na 1.1.0 — consulta do WinGet.** Verificar atualizações passou a executar em um processo separado. O navegador acompanha o resultado, evita buscas duplicadas e permite navegar e encerrar durante a verificação. Uma consulta que ultrapassar 90 segundos expira. Em caso de falha, use Tentar novamente. A busca lenta, o encerramento, o limite de tempo reduzido em teste e a recuperação foram validados com respostas simuladas.
- **Limite que permanece.** O alerta anterior sobre a interface ocupada continua válido para a instalação. A opção Atualizar de um aplicativo continua exigindo confirmação e pode ocupar o servidor até o fim do instalador. A instalação não foi testada nesta versão.

  - **Atualização na 1.4.0.** O bloqueio da navegação descrito acima foi corrigido. Não houve instalação real nos testes.
- **Rede.** Interfaces Wi-Fi ativas podem informar conectividade, taxa do enlace, sinal em dBm, qualidade em barras, autenticação e criptografia. Não há solicitação de localização nem conversão artificial entre barras e dBm. A taxa do enlace não representa a velocidade da internet.
- **Hardware.** Saúde dos discos exibe a classificação fornecida pelo Windows e, quando disponíveis, temperatura, desgaste e horas de uso. A ausência de um indicador não é diagnóstico de saúde. Os valores dependem do controlador, do provedor e das permissões.
- **Impressoras.** Filas mostra porta, estado e driver. Drivers compara o nome com as filas visíveis, inclusive offline. Sem fila detectada é um candidato à revisão. Se a consulta de vínculos estiver incompleta, o painel informa Não foi possível verificar. Não há remoção de drivers nesta versão.

  - **Até a 1.4.1**, a remoção continua desativada. O histórico de filas da 1.3.0 depende dos eventos disponíveis nesta máquina.
- **Segurança.** Exibe o modo do Microsoft Defender, a proteção em tempo real, a data de atualização das assinaturas e a última verificação rápida ou completa registrada. O painel só identifica o Defender como principal quando o Windows informa modo Normal com antivírus e serviço ativos. Nos demais casos, a identidade do principal fica sem confirmação. O modo passivo não demonstra desproteção.
- **Consultas locais.** A carga inicial, as pendências do Windows Update e os diagnósticos acima também usam processos em segundo plano. Atualizar nessas seções relê os indicadores. Um traço representa um valor indisponível. A tela de limpeza mantém seu funcionamento anterior.
- **Compatibilidade.** Para o painel web desta versão use o PowerShell 7. O código usa também recursos nativos do Windows PowerShell para ler os dados de conexão. Os novos diagnósticos são apresentados na interface web.

### 1.2.0 · 17/12/2026 · versão local para validação

**Rede** agora separa a conexão em uso dos demais adaptadores. A interface web consulta as rotas ativas do Windows para IPv4 e IPv6. Se a mesma interface atender às duas famílias, ela terá duas linhas na primeira tabela. Os filtros de interfaces inativas e sem IP continuam na segunda tabela.

- **Seleção da saída.** Entre rotas padrão da mesma família, o painel compara a soma da métrica de rota e da interface. Considera também duas rotas /1 complementares com a mesma saída, comuns em VPNs. Uma rota específica de um destino pode mudar o caminho efetivo. O painel não mede tráfego nem garante acesso à internet. Se houver empate entre saídas, ausência de rota ou falha na consulta, a tela informa o limite encontrado.
- **Rede e adaptador.** As colunas distinguem o SSID ou perfil do Windows do nome do adaptador. Os IPs são endereços da interface na família indicada. O sinal em dBm depende do driver Wi-Fi e não se aplica a cabo ou túnel.
- **Ver mais.** A taxa negociada do enlace não mede a velocidade de internet. Medir latência envia, somente após o clique, um eco ICMP ao gateway exibido. A rota e a interface são conferidas novamente pelo servidor. O eco aguarda até 1,5 segundo e a consulta completa tem limite de 12 segundos. Sem resposta não significa queda. Um túnel sem gateway pode não oferecer medição.
- **Eventos locais.** O painel lê até 200 eventos de conexão e desconexão do WLAN-AutoConfig nos últimos sete dias e exibe no máximo dez desconexões da rede atual. Só relaciona eventos à interface e à rede confirmadas. O horário de conexão precisa pertencer à inicialização atual. A análise distingue solicitação do usuário, possível troca de rede e perda de sinal quando há evidência. Nos demais casos mantém o motivo registrado ou informa que não foi possível classificar. Não há garantia de continuidade do registro. Falta de permissão, associação ambígua ou dados insuficientes resultam em indisponibilidade.
- **Privacidade.** O histórico é consultado localmente, sem ativar logs, localização ou monitoramento residente. Não compartilhe a tela real com nomes de rede, endereços e horários. O teste de latência não usa servidores públicos predefinidos.

Para atualizar, extraia a pasta inteira e use Iniciar Painel.bat. O novo arquivo Rede.ps1 é necessário para a aba Rede.

### 1.2.1 · 17/12/2026 · ajuste local

Em Aplicativos, a tabela de atualizações do WinGet ganhou espaço com a retirada da coluna Aviso. A coluna Ação permanece visível à direita durante a rolagem horizontal. O botão Atualizar continua pedindo confirmação para o aplicativo selecionado.

### 1.3.0 · 17/12/2026 · versão local

- O menu inicia recolhido. Passe o mouse sobre a barra ou navegue com Tab para expandir sem deslocar a página. Retire o ponteiro ou o foco para recolher. Escape também recolhe. Em telas de toque, toque uma vez para abrir e outra para selecionar. A preferência de movimento reduzido é respeitada.
- Segurança incorpora Avançado. A contagem local do Windows Update pode estar desatualizada. Só **Consultar online** ou a repetição dessa consulta busca ofertas pela fonte padrão configurada no Windows (WUA, inclusive políticas corporativas). A busca considera itens visíveis não instalados. Não solicita download nem instalação. A classificação segue BrowseOnly e fica desconhecida quando ausente. Baixada não significa instalada. O horário é local. Falha ou timeout em 90 segundos não equivale a uma busca vazia.
- Impressoras usa o nome exato da fila atual e até 2.000 eventos 307 locais dos últimos 30 dias. Filas renomeadas, nomes reutilizados, retenção do log, filas virtuais e servidores de impressão limitam a interpretação. O tempo decorrido é calculado na consulta. Nenhum log é ativado.
- Hardware mostra uma seleção de dispositivos e versões de driver. Horas são as reportadas pelo contador físico PowerOnHours. A classe padrão MSFT_StorageReliabilityCounter não fornece bytes totais escritos. Só uma extensão explícita LifetimeHostBytesWritten em bytes acumulados do host permitiria mostrar esse valor. Não há estimativa via desgaste, erros ou atividade da sessão.
- As notas das versões anteriores foram preservadas. Não compartilhe capturas reais com nomes de filas, dispositivos ou dados da máquina.


### 1.4.0 · 17/12/2026 · versão local

- **Aplicativos.** A versão 1.1.0 separou a busca. A 1.4.0 corrige o bloqueio do servidor durante a instalação descrito nas notas anteriores. Depois de confirmar um aplicativo, acompanhe a duração e o resultado enquanto usa outras abas. A confirmação de permissões continua a cargo do instalador e do Windows. O painel não calcula porcentagem nem força o encerramento do instalador. A mesma sessão bloqueia novas buscas e instalações, limpeza e encerramento pelo menu durante o processo. Mantenha o terminal aberto. O código de saída do WinGet indica o resultado da operação. Recarregue o inventário para conferir a versão. Esta correção foi validada com instaladores simulados, sem atualizar aplicativos reais.
- **Rede.** O ícone de olho abre os detalhes da rota em uma janela sobreposta. Use Fechar ou Escape para voltar. O canal é consultado pela interface Wi-Fi conectada com WlanQueryInterface, sem varredura. Se o Windows não informar o canal, aparece Indisponível. A medição ao gateway continua manual.
- **Impressoras.** Somente o aviso em Drivers ocupa uma linha. Em telas estreitas, role o aviso horizontalmente. A remoção continua desativada.

### 1.4.1 · 17/12/2026 · versão local

- Revisão das dicas em todas as telas. Os avisos de confirmação, os limites da limpeza e as ressalvas sobre dados incompletos foram preservados.

### Publicação da 1.4.1 · 17/12/2026

A versão reúne as alterações de 1.2.0 a 1.4.1 descritas acima. Em Rede, o ícone de olho substituiu o texto Ver mais na 1.4.0. Os filtros dos demais adaptadores e a medição manual de latência foram mantidos. A 1.4.1 simplifica as dicas sem alterar as confirmações.

O iniciador foi testado no Windows. Os testes de instalação usaram processos fictícios para verificar sucesso, falha, navegação em paralelo e bloqueio de duplicatas. A busca online do Windows Update e os registros de impressão foram simulados. Resultados reais dependem dos serviços, políticas e registros disponíveis.

### 1.5.0 · versão local

- Hardware preserva as especificações e mostra até um minuto de amostras na aba atual. A coleta roda em segundo plano, com intervalo alvo de três segundos entre inícios e limite de 12 segundos por processo. Se uma leitura demorar, não há outra em paralelo. Ao sair de Hardware ou ocultar a aba, novas coletas param. Uma leitura já iniciada pode terminar. O histórico fica na memória da página e desaparece ao recarregá-la.
- CPU mostra o percentual total. RAM compara uso e memória física utilizável pelo Windows, que pode ser menor que a instalada. A GPU mostra o motor mais ocupado entre os disponíveis, agrupando processos do mesmo motor e sem somar motores de vídeo diferentes. O resultado depende do suporte do driver e da janela de amostragem.
- Leitura e escrita são taxas agregadas dos discos físicos em MB/s decimais, com escala variável. A capacidade em GiB aparece separadamente por volume local fixo com letra. O painel não atribui volumes a discos. Leituras ausentes deixam lacunas. Um valor zero só é exibido quando medido. Não é preciso habilitar contadores, instalar bibliotecas ou elevar permissões.

### 1.6.0 · 19/12/2026 · versão local

- **Rede.** A janela de detalhes ganhou margens internas e uma área própria para latência. A coluna Sinal mostra RSSI em dBm quando disponível. Se houver apenas a qualidade do Windows, mostra barras. Sem leitura, a célula Wi-Fi fica vazia. Cabo e VPN continuam com “Não se aplica”. O painel não converte barras em dBm nem faz varredura.
- **Outros usuários.** Para esta consulta opcional, clique com o botão direito em **Iniciar Painel.bat** e escolha **Executar como administrador**. Em Visão geral ou Aplicativos, selecione **Consultar sessões** e expanda o perfil. O painel não solicita elevação automaticamente. Use a execução comum para o uso diário.
- **Alcance.** A lista inclui sessões interativas desta máquina, inclusive desconectadas ainda com logon, exceto a conta que executa o painel. Os dados são da última consulta. Atualizar sessões relê a lista. Ocultar retira o resultado da tela. A consulta não enumera o domínio nem carrega perfis inativos.
- **Aplicativos por perfil.** São lidos nome, editor e versão nas chaves de desinstalação do usuário já carregadas em HKEY_USERS. Registros da máquina ficam no inventário principal. Aplicativos portáteis e pacotes da loja podem faltar. Sem associação inequívoca ou acesso, o inventário aparece indisponível. O painel não executa instaladores de outros perfis. Não compartilhe capturas reais desta lista.

#### Atualização automática opcional

Marque **Atualizar a cada 30 s** para iniciar um ciclo local e repetir a consulta enquanto a aba estiver visível. A opção começa desmarcada a cada abertura. O painel prioriza a tela atual e prepara as demais em sequência. Ciclos longos não se sobrepõem. Ao desmarcar, uma leitura já iniciada pode terminar.

O ciclo atualiza visão geral, volumes, inventário local, carga de baterias identificadas, rede, discos, periféricos, impressoras, Defender e pendências locais. Os gráficos de Hardware mantêm a frequência própria. Tamanho do perfil, outras sessões, latência, prévia de limpeza, pesquisa online e instalações ficam fora do ciclo. A atualização pode ser adiada durante uma instalação ou com uma janela de detalhes aberta.
