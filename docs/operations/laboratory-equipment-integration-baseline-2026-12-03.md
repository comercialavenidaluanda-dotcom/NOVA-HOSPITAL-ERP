# NOVA HOSPITAL ERP — configuração de equipamentos e integração LIS

**Perfil de referência:** Medium · Balanced · All  
**Volume de dimensionamento:** 50–200 análises/dia (a confirmar por estudo de procura)  
**Estado:** configuração aprovada como referência técnica; equipamentos ainda não adquiridos/instalados.

## Configuração de referência

| Área | Modelo de referência | Requisito |
|---|---|---|
| Hematologia | Mindray BC-5150 | Hemograma com diferencial de 5 partes; validar rendimento real e LIS |
| Bioquímica | Mindray BS-240E + ISE | Confirmar módulo ISE, menu, rendimento e interface |
| Imunologia | Mindray CL-2600i | Quimioluminescência; confirmar ensaios e consumíveis |
| Coagulação | Mindray C3510 | PT/INR, APTT, fibrinogénio, TT e D-dímero conforme menu |
| Urinálise | Mindray EU-5600 | Físico-química e sedimento; confirmar integração |
| Gasometria | Radiometer ABL90 FLEX (candidato) | Confirmar parâmetros, consumíveis, assistência e custo/teste |

Os modelos são referências para consulta ao mercado, não uma adjudicação. Exigir proposta equivalente quando haja vantagem comprovada e serviço local.

## Arquitectura de integração

1. NOVA HOSPITAL ERP gera pedido, identificador de amostra e etiqueta de código de barras.
2. Middleware/LIS Gateway gere as filas de mensagens e o mapeamento de códigos.
3. Interface do analisador recebe pedidos (quando suportado) e devolve resultados.
4. ERP associa resultados ao pedido, paciente, episódio, amostra, equipamento e método.
5. Resultados passam por verificações técnicas, alertas e validação por profissional autorizado.
6. Falhas ficam em fila para reprocessamento idempotente, sem duplicar resultados.

### Protocolos

- HL7 v2 para mensagens laboratoriais, quando suportado e documentado.
- ASTM E1381/E1394 ou implementação ASTM equivalente, conforme o fabricante.
- TCP/IP, serial ou protocolo proprietário apenas com especificação formal e teste de interoperabilidade.
- Nunca guardar palavras-passe ou chaves nos registos de configuração; guardar apenas referência a segredo gerido no servidor.

### Requisitos de segurança e dados

- Rede dos analisadores segmentada da rede administrativa e dos postos gerais.
- Middleware como único ponto de comunicação com o ERP; não expor analisadores à Internet.
- TLS/VPN ou túnel seguro entre gateway e serviços remotos, quando aplicável.
- RLS por organização e unidade; privilégios mínimos.
- Registo de metadados e hash SHA-256 da mensagem; não guardar payload clínico bruto no log de integração.
- Idempotência por equipamento + identificador de mensagem.
- Resultados nunca são publicados como validados sem aprovação profissional.
- Valores críticos geram alertas e confirmação de recepção conforme política do laboratório.

## Dados de cadastro por equipamento

- Código patrimonial, fabricante, modelo, número de série, unidade, departamento e localização.
- Estado físico, instalação, calibração, manutenção e fornecedor.
- Protocolo, modo de comunicação, host/porta ou endpoint, versão do software e referência de segredo.
- Estado de integração: planeado, configuração, teste, ligado, pausado ou erro.
- Última comunicação, último erro e histórico de intervenções.

## Mapeamento de exames

Cada teste do analisador deve mapear para um exame do catálogo institucional:
- Código local do catálogo e código do fabricante;
- Nome do ensaio, método, tipo de amostra e unidade;
- Versão do mapeamento e estado activo;
- Regras de conversão de unidade apenas quando aprovadas e documentadas.

Não aceitar mapeamento automático baseado apenas em semelhança textual.

## Testes de aceitação

1. Pedido emitido no ERP chega ao analisador correto.
2. Código de barras identifica inequivocamente a amostra.
3. Resultado, unidade, método e flags são transmitidos sem alteração.
4. Resultado repetido/corrigido é versionado e não duplica o pedido.
5. Amostra/paciente errados são rejeitados ou colocados em quarentena.
6. Falha de rede preserva a fila e permite reenvio idempotente.
7. Valor crítico gera alerta, confirmação e auditoria.
8. Utilizador sem permissão não configura interfaces nem valida resultados.
9. Controlo de qualidade reprovado bloqueia a libertação de resultados conforme procedimento local.
10. Teste de recuperação e reconciliação é aprovado pelo responsável do laboratório.

## Pedido de proposta comercial

Solicitar preço unitário e global, transporte até Luanda, instalação, formação, garantia, manutenção, consumíveis, reagentes, calibradores, controlos, licenças/middleware, documentação HL7/ASTM, custo por teste reportável e custo total de propriedade para 36 meses.

O fornecedor deve declarar presença/assistência técnica em Angola, tempos de resposta, disponibilidade de peças e prazo de reposição de reagentes. Exigir demonstração e teste de interface antes da aceitação.

## Prioridades

- P1: hematologia, bioquímica + ISE, imunologia, coagulação, urinálise, middleware e integração de todos.
- P2: gasometria (condicionada à validação de custo/serviço local), microbiologia e antibiograma.
- P3: biologia molecular/PCR e automação pré/pós-analítica.

## Limite de prontidão

A migração cria a estrutura de configuração e rastreabilidade, não uma ligação física aos equipamentos. Estado “ligado” só deve ser atribuído pelo processo de teste de integração após troca real de mensagens e aprovação do laboratório. Os equipamentos devem permanecer como planeados até aquisição, instalação e aceitação.
