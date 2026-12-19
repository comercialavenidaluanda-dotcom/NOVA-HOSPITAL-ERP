# OT-040 — Administração Pública e Rede Nacional de Saúde

**Projecto:** NOVA HOSPITAL ERP  
**Estado:** PROPOSTA TÉCNICA / AUDITORIA INICIAL — não homologada  
**Branch:** `feat/ot-040-administracao-publica-saude`  
**Base auditada:** `main` em `c762ebc8ae8dff2b09c1e5be796f019a14639953` (18-12-2026)  
**Regra:** evolução incremental; não substituir módulos, não alterar schemas existentes sem reconciliação, não aplicar migrações nem publicar sem revisão e autorização específica.

## 1. Objectivo

Evoluir o NOVA HOSPITAL ERP para suportar, além da gestão de cada unidade sanitária, a supervisão administrativa e operacional da rede pública de saúde: nível nacional/central, provincial, municipal e unidade hospitalar.

A plataforma deve apoiar a gestão e a decisão com dados agregados, mantendo os registos clínicos identificáveis apenas nos contextos assistenciais autorizados.

## 2. Evidência observada na auditoria inicial

### Já identificado no código

- Tipos de instituição que incluem Administração / gestão pública de saúde.
- Âmbito administrativo Nacional/Central, Provincial, Municipal, Autónoma e Empresa Pública.
- Campos para entidade de tutela, unidade orçamental, autonomia administrativa/financeira e contrato de prestação de serviços público.
- Opções de financiamento público e misto.
- Códigos de módulos para orçamento público, cabimentação/compromissos, contratação pública, prestação de contas e gestão multiunidade.
- Módulo de análises institucionais com filtros de período, unidade e departamento, indicadores assistenciais e capacidade de internamento.
- Módulos de aprovisionamento, inventário patrimonial, segurança/auditoria e manutenção.

### Lacunas confirmadas no código consultado

- Os quatro módulos públicos são descritos na interface como “configuração pública preparada” e execução específica em desenvolvimento.
- Não foi encontrada evidência no `index.html` consultado de um painel operacional de Administração Nacional da Saúde.
- Não foi encontrada evidência de catálogo territorial completo das 21 províncias, municípios e unidades sanitárias.
- Não foi encontrada evidência de integração DHIS2 funcional nem de fluxo de vigilância epidemiológica.
- Os indicadores do módulo analítico são institucionais; não foi comprovada consolidação nacional/provincial multi-organização.
- A existência dos módulos e campos não prova homologação, conformidade legal ou funcionamento ponta-a-ponta.

## 3. Âmbito funcional proposto

### OT-040.1 — Administração Nacional da Saúde

- Painel nacional com visão consolidada e filtros por província, município, unidade, tipologia e período.
- Indicadores de actividade, capacidade instalada, camas, ocupação, urgências, consultas, internamentos, diagnósticos, farmácia, recursos humanos e equipamentos.
- Comparação entre períodos e identificação de unidades sem submissão/actualização de dados.
- Perfis separados para administração nacional, provincial, municipal e direcção da unidade.
- Dados clínicos nominais não devem ser apresentados no painel nacional; usar agregação e regras de minimização.

### OT-040.2 — Mapa Sanitário e catálogo territorial

- Catálogo versionado das 21 províncias, municípios e comunas, sujeito à fonte oficial e à validação administrativa.
- Registo da rede de hospitais, centros de saúde, postos, maternidades, laboratórios, centros de referência e depósitos de medicamentos.
- Identificador institucional estável, georreferenciação, nível de referência, capacidade e serviços disponíveis.
- Filtros e mapa territorial; histórico de alterações e validação por autoridade competente.
- Não inventar unidades, coordenadas, capacidades ou designações oficiais.

### OT-040.3 — Orçamento, cabimentação e compromissos públicos

- Orçamento aprovado por exercício, programa, projecto, rubrica, fonte de financiamento e unidade orçamental.
- Dotações iniciais, reforços, cativações, transferências e saldo disponível.
- Cabimentação/reserva antes do compromisso; bloqueio de compromissos acima do saldo autorizado.
- Circuito de aprovação com segregação de funções e delegações formais.
- Execução financeira reconciliada com compras, contratos, recepção, facturas e pagamentos.
- Exportação de mapas de execução e prestação de contas, com trilho de auditoria.

### OT-040.4 — Contratação pública e aprovisionamento

- Plano anual de contratação e ligação à necessidade clínica/operacional.
- Procedimentos, fundamentação, peças, convites, propostas, avaliação, decisão, contrato e adendas.
- Cadastro e avaliação de fornecedores; conflitos de interesse e declarações quando exigidos.
- Recepção quantitativa/qualitativa, conformidade, facturas e pagamentos.
- Rastreabilidade do procedimento ao orçamento e ao bem/serviço recebido.
- Regras parametrizadas após validação jurídica da legislação e dos procedimentos aplicáveis.

### OT-040.5 — DHIS2 e interoperabilidade

- Desenhar camada de integração desacoplada, com filas, validação, idempotência, reconciliação e registo de erros.
- Mapear indicadores e conjuntos de dados aprovados pelo Ministério da Saúde.
- Exportar/importar apenas os dados autorizados, com proveniência e data de extracção.
- Não declarar integração DHIS2 activa até existir ambiente, credenciais, especificação, testes de contrato e aceitação do responsável nacional.
- Avaliar identificador único do utente e interoperabilidade com sistemas nacionais sem duplicar o registo clínico.

### OT-040.6 — Vigilância epidemiológica e resposta

- Notificação e acompanhamento de eventos segundo definições e fluxos oficiais.
- Alertas por limiar, território e período, com revisão por profissional autorizado.
- Indicadores agregados e exportação para os sistemas nacionais designados.
- Registo de confirmação, investigação, medidas, encerramento e auditoria.
- Regras de confidencialidade, minimização e acesso restrito a dados identificáveis.

### OT-040.7 — Qualidade, supervisão e prestação de contas

- Indicadores de segurança do doente, tempos de resposta, reclamações, satisfação, incidentes e auditorias.
- Planos correctivos, responsáveis, prazos e evidências.
- Relatórios para direcções, tutela e órgãos de fiscalização, conforme permissões.
- Histórico imutável de alterações relevantes e exportações identificadas.

## 4. Modelo de acesso e segurança

- Isolamento por organização e unidade, com âmbito administrativo explícito.
- Acesso hierárquico apenas às unidades subordinadas formalmente atribuídas.
- Separação entre permissões clínicas, administrativas, financeiras, auditoria e supervisão.
- Painéis de supervisão preferencialmente agregados; acesso nominal apenas quando legalmente justificado e autorizado.
- RLS e autorização no servidor; nunca confiar apenas em filtros de interface.
- Logs de consulta/exportação de dados sensíveis, com retenção e acesso definidos.
- Testes negativos obrigatórios: província A não consulta unidades da província B; unidade não consulta outra organização; utilizador financeiro não altera registos clínicos.

## 5. Plano de implementação incremental

1. **Fase A — Reconciliação:** inventariar schemas, tabelas, RPCs, permissões, funções, dados territoriais e módulos já existentes; mapear dependências e migrações.
2. **Fase B — Especificação e protótipo:** aprovar modelo territorial, matriz de acesso, indicadores e protótipo de painel, sem alterações de produção.
3. **Fase C — Catálogo territorial:** introduzir catálogo oficial versionado e relações territoriais apenas após fonte oficial e revisão de chaves/constraints.
4. **Fase D — Painel nacional:** agregar dados por unidade/província com testes de isolamento e reconciliação dos totais.
5. **Fase E — Finanças públicas:** ligar orçamento, cabimentação, compromissos e contratação ao aprovisionamento existente.
6. **Fase F — Interoperabilidade:** implementar conectores DHIS2 e vigilância após especificações, credenciais e ambiente de testes oficiais.
7. **Fase G — Homologação:** testes funcionais, segurança, desempenho, recuperação, aceitação institucional e dossier de evidências.

## 6. Critérios de aceitação

- Os 21 territórios provinciais e respectivos municípios são provenientes de fonte oficial validada e versionada.
- Cada unidade sanitária tem identificador único, tipo, localização validada, tutela e estado operacional.
- Os totais nacionais reconciliam com a soma dos níveis territoriais e com os registos de origem.
- Nenhum utilizador ultrapassa o âmbito administrativo ou clínico autorizado.
- O circuito orçamental impede compromisso sem dotação disponível e regista aprovações.
- Cada procedimento de contratação é rastreável do plano à recepção e pagamento.
- A integração DHIS2 só passa a “activa” após testes de contrato e aceitação formal.
- Exportações e relatórios são reproduzíveis, datados, identificados e auditáveis.
- Não existem regressões nos módulos hospitalares existentes.

## 7. Referências de enquadramento a validar juridicamente

- Plano de Desenvolvimento Nacional 2023–2027, prioridade 18.5.2: integração dos sistemas de informação, gestão hospitalar, vigilância epidemiológica, logística de medicamentos/equipamentos, DHIS2 e registo único do utente.
- Regime Jurídico da Gestão Hospitalar: instrumentos de gestão, autonomia, orçamento, receitas/despesas, fiscalização e auditoria interna.
- Lei de Bases do Sistema de Saúde n.º 2/26: confidencialidade, interoperabilidade, rastreabilidade e Sistema Nacional de Informação Sanitária.
- Orientações públicas do MINSA/OMS sobre uniformização de registos digitais, segurança do doente, qualidade, indicadores e integração do sistema de saúde.

Estas referências orientam requisitos; não constituem declaração de conformidade legal do produto.

## 8. Estado e restrições

- Esta OT é documentação de auditoria e proposta, não implementação funcional.
- Nenhuma migração, alteração de schema, alteração de permissões, integração externa ou publicação é autorizada por este documento.
- A próxima etapa técnica deve ser uma reconciliação read-only de Supabase e GitHub, seguida de desenho de solução e revisão do SQL completo, caso seja necessário.
- Não marcar qualquer módulo público como concluído sem evidência de teste e aceitação.
