# Painel de Suporte Windows

Painel local para consultar o estado de um computador Windows pelo navegador. Reúne informações do sistema, hardware, rede, aplicativos, bateria e atualizações. A consulta inicial é local. Ações que alteram arquivos ou programas exigem confirmação.

## Como iniciar

1. Use Windows 10 ou 11 com PowerShell 7 de 64 bits. Se necessário, [instale o PowerShell 7](https://learn.microsoft.com/pt-br/powershell/scripting/install/installing-powershell-on-windows) antes de abrir o painel.
2. Baixe o ZIP e extraia todo o conteúdo para uma pasta gravável. Mantenha os arquivos juntos.
3. Dê dois cliques em **Iniciar Painel.bat** com uma conta comum. Mantenha o terminal aberto enquanto usa o painel.

O navegador padrão abre automaticamente. O servidor escuta apenas na interface de loopback, em uma porta local escolhida a cada execução. Não compartilhe o endereço de abertura, que inclui uma chave temporária de sessão. Use **Recarregar dados** para consultar o computador novamente.

Para encerrar o servidor, clique em **Encerrar painel** ou pressione **Ctrl+C** no terminal do painel. Fechar a aba por si só mantém o processo ativo.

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

## Antes de alterar a máquina

**Aplicativos.** O arquivo catalogo.csv vem apenas com o cabeçalho. Para uma comparação local, preencha nome, editor e versão de referência. O aviso de revisão depende desse catálogo. A comparação aceita versões numéricas de dois a quatro componentes.

**Verificar atualizações** consulta a fonte online do WinGet somente quando solicitado. É necessário ter o WinGet disponível e acesso à internet. A lista pode omitir versões desconhecidas ou truncadas. A consulta não instala programas.

Para instalar, selecione **Atualizar** no aplicativo desejado e confira o identificador e a versão antes de confirmar. Salve seu trabalho. O instalador pode solicitar permissões, instalar dependências ou fechar aplicativos. A interface pode ficar ocupada até a conclusão. Acompanhe o terminal e faça uma nova consulta depois.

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
- **Rede.** Interfaces Wi-Fi ativas podem informar conectividade, taxa do enlace, sinal em dBm, qualidade em barras, autenticação e criptografia. Não há solicitação de localização nem conversão artificial entre barras e dBm. A taxa do enlace não representa a velocidade da internet.
- **Hardware.** Saúde dos discos exibe a classificação fornecida pelo Windows e, quando disponíveis, temperatura, desgaste e horas de uso. A ausência de um indicador não é diagnóstico de saúde. Os valores dependem do controlador, do provedor e das permissões.
- **Impressoras.** Filas mostra porta, estado e driver. Drivers compara o nome com as filas visíveis, inclusive offline. Sem fila detectada é um candidato à revisão. Se a consulta de vínculos estiver incompleta, o painel informa Não foi possível verificar. Não há remoção de drivers nesta versão.
- **Segurança.** Exibe o modo do Microsoft Defender, a proteção em tempo real, a data de atualização das assinaturas e a última verificação rápida ou completa registrada. O painel só identifica o Defender como principal quando o Windows informa modo Normal com antivírus e serviço ativos. Nos demais casos, a identidade do principal fica sem confirmação. O modo passivo não demonstra desproteção.
- **Consultas locais.** A carga inicial, as pendências do Windows Update e os diagnósticos acima também usam processos em segundo plano. Atualizar nessas seções relê os indicadores. Um traço representa um valor indisponível. A tela de limpeza mantém seu funcionamento anterior.
- **Compatibilidade.** Para o painel web desta versão use o PowerShell 7. O código usa também recursos nativos do Windows PowerShell para ler os dados de conexão. Os novos diagnósticos são apresentados na interface web.
