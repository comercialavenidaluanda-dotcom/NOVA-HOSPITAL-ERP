# NOVA HEALTH ERP — Modelo de cadastro institucional adaptativo

**Estado:** especificação técnica inicial — branch de trabalho, não publicada em produção  
**Data:** 2026-12-11  
**Base técnica auditada:** Supabase `kpeoczaqxucumgunfweq`, repositório `NOVA-HOSPITAL-ERP`

## 1. Objectivo

Evoluir o NOVA HOSPITAL ERP para uma plataforma configurável para todo o ecossistema da saúde. O produto deverá adaptar a experiência e os módulos ao tipo de instituição, especialidades, dimensão, estrutura operacional e modelo de financiamento, sem criar uma aplicação ou base de dados separada por especialidade.

O nome NOVA HOSPITAL ERP pode manter-se como identificação do produto existente durante a transição; NOVA HEALTH ERP é o posicionamento/plataforma abrangente proposto. A alteração de marca não deve ser feita automaticamente nesta fase.

## 2. Resultado da auditoria da estrutura actual

Já existem componentes reutilizáveis:
- `core.organizations`: entidade institucional, país, moeda, idioma, fuso horário e estado.
- `core.facilities` e `core.departments`: unidades e departamentos.
- `core.organization_registration_profiles`: NIF, registo comercial, contactos, morada e administrador.
- `core.organization_capacity_profiles`: tipo institucional, colaboradores, dimensão, número de unidades, modelo operacional, linhas de serviço, internamento e capacidade.
- `hospital.organization_service_catalog`: activação de serviços por instituição/unidade/departamento.
- RPCs `core.register_organization_account`, `core.get_organization_capacity_blueprint`, `core.get_organization_profile` e `core.update_organization_profile`.
- O front-end já contém formulário de adesão, selecção de linhas de serviço, onboarding de capacidade e renderização de módulos a partir de `service_lines`.

Limitações verificadas:
- O registo só aceita actualmente os tipos `medical_office`, `clinic`, `polyclinic`, `hospital`, `maternity`, `diagnostic_center`, `psychology_clinic`, `rehabilitation_center`, `day_surgery`, `hospital_network` e `other`.
- As linhas de serviço aceites estão limitadas a 12 códigos: outpatient, inpatient, emergency, surgery, maternity, pediatrics, laboratory, imaging, pharmacy, psychology, rehabilitation e home_care.
- O formulário não distingue natureza jurídica/institucional (privada, pública, PPP) nem recolhe tutela, órgão público, unidade orçamental ou autonomia financeira.
- Não existe ainda uma matriz explícita de especialidades clínicas (odontologia, ortopedia, psiquiatria, cardiologia, etc.) separada das linhas operacionais.
- O catálogo actual de módulos é orientado sobretudo ao hospital; especialidades não devem ser representadas artificialmente como departamentos ou como linhas de serviço genéricas.

## 3. Modelo funcional pretendido

### 3.1 Natureza institucional
- `private`: entidade privada.
- `public`: instituição pública/Estado.
- `public_private_partnership`: parceria público-privada.
- `non_profit`: entidade sem fins lucrativos/associativa, se aplicável.

A natureza institucional é distinta do tipo de estabelecimento. Exemplo: uma clínica dentária pode ser privada, pública ou PPP.

### 3.2 Tipos de estabelecimento
- `health_center`: centro de saúde.
- `health_post`: posto de saúde.
- `medical_office`: consultório médico.
- `general_clinic`: clínica geral.
- `specialty_clinic`: clínica especializada.
- `polyclinic`: policlínica.
- `hospital`: hospital.
- `maternity`: maternidade.
- `diagnostic_center`: centro de diagnóstico.
- `laboratory`: laboratório.
- `imaging_center`: centro de imagiologia.
- `rehabilitation_center`: centro de reabilitação.
- `mental_health_center`: unidade de saúde mental.
- `day_surgery`: cirurgia de ambulatório.
- `home_care_provider`: prestador de cuidados domiciliários.
- `occupational_health_provider`: medicina do trabalho.
- `health_network`: grupo/rede de unidades.
- `other`: outro, com descrição obrigatória.

A compatibilidade com valores antigos deve ser mantida por mapeamento, sem reescrever registos existentes.

### 3.3 Especialidades clínicas
Especialidades seleccionáveis, independentes do tipo de estabelecimento:
- Medicina geral e familiar; medicina interna; pediatria; neonatologia.
- Medicina dentária/estomatologia.
- Ortopedia e traumatologia.
- Psicologia clínica; psicologia infantil; neuropsicologia.
- Psiquiatria; saúde mental.
- Cardiologia; neurologia; neurocirurgia.
- Ginecologia e obstetrícia; urologia.
- Oftalmologia; otorrinolaringologia; dermatologia.
- Endocrinologia; pneumologia; gastroenterologia; nefrologia.
- Fisioterapia; medicina física e reabilitação; terapia ocupacional; terapia da fala.
- Nutrição; enfermagem; vacinação.
- Análises clínicas; anatomia patológica; imagiologia/radiologia.
- Hemodiálise; oncologia; cuidados paliativos; medicina do trabalho; medicina desportiva.
- Outras especialidades configuráveis mediante validação.

Cada especialidade terá código estável, nome, categoria, estado e requisitos de activação. A instituição poderá activar várias especialidades e associá-las a uma ou mais unidades/departamentos.

### 3.4 Linhas operacionais
Manter separadas as linhas de serviço já existentes (consulta externa, internamento, urgência, cirurgia, maternidade, pediatria, laboratório, imagiologia, farmácia, psicologia, reabilitação e cuidados domiciliários). Acrescentar novas linhas apenas quando representarem capacidade operacional transversal, não uma especialidade individual.

### 3.5 Modelos de negócio e financiamento
- Particular.
- Seguradoras/convénios.
- Contratos empresariais.
- Orçamento do Estado.
- Receitas próprias públicas.
- Financiamento por programas/projectos.
- Doações/subvenções.
- Modelo misto.

A selecção do modelo financeiro configura funcionalidades e relatórios; não determina automaticamente o regime fiscal nem autoriza emissão fiscal. Regimes fiscais, AGT e regras de contratação pública exigem configuração e validação específicas.

## 4. Configuração automática por perfil

Exemplos:
- Clínica dentária: odontograma, plano por dente, tratamentos faseados, radiografias, materiais dentários, orçamentos e cobranças por tratamento.
- Clínica de ortopedia: história musculoesquelética, lesões, exames associados, ortóteses/próteses, procedimentos e reabilitação.
- Clínica de psicologia: avaliação, plano de intervenção, sessões, evolução, consentimentos e gestão de pacotes.
- Clínica de psiquiatria: avaliação psiquiátrica, seguimento, medicação, reconciliação terapêutica e acesso reforçado a registos sensíveis.
- Centro de saúde: triagem, medicina geral, enfermagem, vacinação, saúde materno-infantil, referenciação e indicadores de actividade.
- Laboratório/imagiologia: pedidos, catálogo técnico, amostras/exames, equipamentos, qualidade e resultados.

Os modelos são templates de configuração. Só activam módulos existentes e aprovados; funcionalidades especializadas ainda não desenvolvidas ficam identificadas como pendentes, não simuladas.

## 5. Dados públicos e governação

Para instituições públicas, recolher conforme aplicável:
- Ministério/órgão de tutela e entidade supervisora.
- Código oficial da instituição e unidade orçamental.
- Estatuto jurídico e autonomia administrativa/financeira.
- Exercício económico e enquadramento orçamental.
- Fontes de financiamento, programas e projectos.
- Responsáveis institucionais e delegações de competência.

Não assumir que todas as instituições públicas têm o mesmo regime. O cadastro deverá permitir campos não aplicáveis e validação documental. A configuração orçamental deve reutilizar os módulos financeiros/orçamentais existentes, sem confundir dotação, cabimentação, compromisso, liquidação e pagamento.

## 6. Princípios de arquitectura

1. Multi-tenant: manter `organization_id` em todos os dados institucionais e validar isolamento por RLS.
2. Aditivo: não eliminar nem renomear tabelas, funções, códigos ou valores existentes.
3. Catálogos normalizados: natureza, tipos de estabelecimento, especialidades e modelos financeiros em catálogos versionáveis.
4. Especialidades separadas de linhas de serviço e departamentos.
5. Activação por instituição e unidade, com estado (disponível, activo, suspenso) e histórico/auditoria.
6. Permissões mínimas por módulo e especialidade; dados de saúde mental e outras áreas sensíveis com controlo de acesso específico.
7. Compatibilidade retroactiva: organizações actuais continuam a funcionar sem preenchimento obrigatório imediato dos novos campos.
8. Não provisionar departamentos, camas ou serviços sem confirmação explícita do administrador.
9. Não activar fiscalidade, AGT, contratação pública ou emissão documental apenas por inferência do tipo institucional.

## 7. Plano de implementação incremental

### Fase 1 — Catálogos e perfil adaptativo
- Criar catálogo de tipos de estabelecimento, natureza institucional, especialidades e modelos de negócio.
- Adicionar campos opcionais ao perfil de capacidade/registo.
- Criar associação instituição-especialidade e, quando aplicável, unidade-especialidade.
- Criar RPCs autenticadas para ler e actualizar a configuração com validação de permissões.
- Preparar seeds idempotentes e códigos estáveis.

### Fase 2 — Formulário de adesão
- Separar natureza institucional, tipo de estabelecimento, especialidades e linhas operacionais.
- Mostrar campos adicionais para instituições públicas/PPP.
- Adaptar validação do formulário e payload de registo.
- Preservar o fluxo de confirmação de email e criação do administrador.

### Fase 3 — Catálogo de módulos e templates
- Gerar recomendações de módulos a partir do perfil.
- Permitir ao administrador rever e confirmar a activação.
- Mostrar funcionalidades indisponíveis como roadmap, nunca como funcionalidades concluídas.
- Associar cada especialidade a workflows e permissões aprovados.

### Fase 4 — Modelos financeiros e de gestão
- Configurar preços, tabelas, seguradoras, contratos, fontes de financiamento e orçamento.
- Separar regras privadas e públicas.
- Integrar com faturação/contabilidade/orçamento já existentes, após auditoria das dependências.

### Fase 5 — Testes e disponibilização
- Testes de regressão para organizações existentes.
- Testes de isolamento multi-tenant e RLS.
- Testes de registo privado, público, PPP e sem fins lucrativos.
- Testes por especialidade e por dimensão.
- Testes de acessibilidade e responsividade do formulário.
- PR, revisão, CI, homologação e aprovação explícita antes de merge/deploy.

## 8. Critérios de aceitação

- Uma clínica dentária privada consegue registar-se, seleccionar odontologia e activar apenas os módulos necessários.
- Uma clínica de psicologia consegue seleccionar psicologia e psicologia infantil sem receber módulos de internamento por defeito.
- Uma instituição pública consegue registar tutela e dados orçamentais sem ser tratada como empresa privada por omissão.
- Uma instituição PPP consegue indicar os dois enquadramentos e configurar financiamento misto.
- Uma rede pode associar especialidades a diferentes unidades.
- Os dados e módulos de organizações já existentes mantêm-se intactos.
- As permissões impedem utilizadores de uma instituição de consultar dados de outra.
- O onboarding não activa módulos clínicos ou financeiros sensíveis sem confirmação e permissões adequadas.

## 9. Estado desta entrega

### Implementado na branch de desenvolvimento
- Migration aditiva `supabase/migrations/20261211070000_nova_health_adaptive_institution_catalogs.sql`.
- Catálogos de natureza institucional, tipos de estabelecimento, especialidades e modelos de negócio.
- Tabelas de configuração institucional, modelos financeiros e especialidades por organização/unidade.
- RLS e políticas de leitura/gestão por permissões institucionais.
- Formulário de adesão actualizado com natureza, tipo de estabelecimento, especialidades, modelos de financiamento e campos de tutela/autonomia para entidades públicas.
- Compatibilidade com o RPC de registo existente através do mapeamento dos novos tipos para os códigos legados aceites pelo backend actual.
- Persistência do perfil adaptativo após confirmação do email e criação da organização.

### Ligação às funcionalidades já existentes
- O cadastro não cria módulos paralelos por especialidade.
- O frontend resolve as especialidades seleccionadas para os códigos de módulos já existentes no ERP.
- A configuração institucional e as especialidades são carregadas do perfil da organização e da tabela `core.organization_specialties`.
- A navegação passa a apresentar apenas os módulos correspondentes à natureza, tipo de estabelecimento, linhas de serviço e especialidades.
- Exemplos de associação:
  - Medicina dentária: Consulta externa, Processo clínico, Diagnóstico, Farmácia, Profissionais e Financeiro.
  - Ortopedia: Consulta externa, Processo clínico, Internamento, Cirurgia, Diagnóstico, Reabilitação, Profissionais e Financeiro.
  - Psicologia / Psiquiatria: Psicologia, Processo clínico, Consulta externa, Profissionais e Financeiro; a Psiquiatria também pode utilizar Internamento e Urgência.
  - Centro de saúde: Consulta externa, Urgência, Pediatria, Enfermagem, Diagnóstico, Farmácia e gestão.
- Os módulos especializados existentes mantêm as suas rotas e implementações; os novos perfis apenas determinam a sua associação e visibilidade.

### Verificações efectuadas
- A migration foi executada em transacção de ensaio terminada com `ROLLBACK`; o SQL foi aceite pelo PostgreSQL 17.
- Verificação posterior confirmou que nenhuma das sete novas tabelas ficou persistida no projecto Supabase.
- O JavaScript inline do `index.html` passou a validação sintáctica.
- Não foram alteradas tabelas existentes, constraints legadas, dados de instituições, funções de registo existentes ou a branch `main`.

### Limitações / próximos passos
- A migration ainda não foi aplicada ao projecto Supabase.
- O formulário e a persistência adaptativa estão na branch de desenvolvimento e não estão publicados na Vercel.
- Falta executar testes autenticados de ponta a ponta para instituição privada, pública, PPP, várias especialidades, repetição segura após falha e isolamento multi-tenant.
- Falta carregar e testar as novas tabelas no ambiente de homologação antes de qualquer merge ou deploy.
- A configuração de módulos especializados deve ser ligada aos módulos reais apenas depois de validar cada workflow; a selecção de uma especialidade não declara automaticamente que todas as funcionalidades clínicas dessa especialidade já estão concluídas.

Esta entrega é uma implementação preparada para revisão, ainda não uma activação operacional em produção.
