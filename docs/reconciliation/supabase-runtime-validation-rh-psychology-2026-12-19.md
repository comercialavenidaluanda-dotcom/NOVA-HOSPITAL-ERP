# Validação real Supabase e integração RH/Psicologia
**Data:** 2026-12-19  
**Projecto Supabase:** NOVA HOSPITAL ERP — `kpeoczaqxucumgunfweq`  
**Estado:** leitura e revisão estática; sem alterações de produção.

## 1. Identificação correcta do projecto
A listagem oficial de projectos confirmou que o projecto NOVA HOSPITAL ERP tem ref `kpeoczaqxucumgunfweq` (termina em q), região `eu-west-1`, PostgreSQL 17.11.0.018 e estado `ACTIVE_HEALTHY`. A referência `kpeoczaqxucumgunfwec` usada num apontamento anterior não corresponde à ref devolvida pela listagem actual; usar a ref confirmada acima em todas as operações futuras.

## 2. PostgREST / OT-032
Consulta read-only a `pg_db_role_setting` confirmou a configuração actual do role `authenticator`:
`pgrst.db_schemas=public,graphql_public,storage,clinical,core,documents,fiscal,hospital,patient,pharmacy,psychology`.
O histórico Supabase contém 383 migrações e inclui:
- `20261218223704 / ot_032_expose_psychology_schema`
- `20261218223740 / ot_032_hr_document_templates`

Os conteúdos SQL encontrados no PR #82 correspondem aos nomes registados no histórico. Portanto, OT-032 já está aplicado no projecto identificado; não voltar a executar estas migrações. A lista PostgREST actualmente configurada coincide com a lista da migração de exposição de schema.

## 3. Estrutura real disponível
A consulta de tabelas devolveu 112 tabelas nos schemas `psychology`, `hospital`, `core` e `documents` (a selecção inclui estes quatro schemas). Foram confirmadas 19 tabelas no schema `psychology`, todas com RLS activo:
- clínicas, serviços, utentes, responsáveis e ligações utente-responsável;
- consentimentos, consultas, avaliações, planos e sessões;
- notas de sessão, profissionais, especialidades e associações a clínicas/serviços;
- equipa assistencial, eventos de consulta, disponibilidade e ausências.

As tabelas de Psicologia devolvem 0 registos na contagem apresentada. `hospital.professionals` também devolve 0 registos. Isto indica que a estrutura existe, mas não há registos operacionais visíveis na contagem consultada. Não foi criado qualquer utente ou profissional de teste.

Não foi encontrada nenhuma tabela no schema `hr`. `hospital.professionals` contém dados de directório profissional (código, categoria, especialidade, cédula/licença, validade, vínculo, unidade, departamento e estado), mas não substitui um sistema de RH com processos individuais, contratos, férias, assiduidade, remunerações, avaliações e processamento salarial.

## 4. Edge Function de convite
A função `hospital-invite-professional` existe, está ACTIVE, versão 6 e `verify_jwt=true`. A revisão do código confirma:
- valida a sessão do utilizador;
- valida categoria profissional e compatibilidade de role;
- chama `hospital_can_invite_professional` para validar autorização e âmbito da unidade/departamento;
- convida ou reutiliza conta Auth e provisiona o profissional através de RPC;
- exige que a atribuição de perfil administrativo seja feita por group owner.

A existência e o estado activo da função não comprovam que o fluxo funcione para todos os perfis; ainda são necessários testes de browser autenticado e validação do resultado real.

## 5. Correção da correspondência entre PRs e branches
A leitura dos metadados actuais dos PRs corrigiu o mapeamento indicado no relatório anterior:
- PR #80 aponta para `feat/ot-rh-psychology-functional-workspaces` (HEAD `2dddcde959de38d25add17fdd9f69383a8f55dc4`). Tem Preview Vercel READY registado no comentário do PR.
- PR #81 aponta para `feat/ot-rh-psychology-production-workspaces` (HEAD `d917afb28236c9b626bfc3656ab7011509b3ee76`). É a versão mais desenvolvida, incluindo edição de ficha profissional, planos, sessões e consentimentos. O PR continua Draft; o comentário mais recente de Vercel indica bloqueio por limite diário de deployments, não falha de compilação confirmada.
- Ambas as branches divergem em 11 commits desde a mesma base `main`; não integrar em sequência.

A versão #81 é a melhor base de trabalho funcional para Psicologia e directório RH, sujeita a testes. A versão #80 é alternativa anterior e não deve ser fundida juntamente com #81.

## 6. Bloqueio de integração no index de produção
A versão actual de `main/index.html` não contém referências aos ficheiros `psychology-module.js` nem `human-resources-module.js`, nem referências a `window.NOVA_PsychologyModule` ou `window.NOVA_HRModule`. A branch #81 adiciona os dois scripts externos e liga os renderizadores/navegação. Isto explica por que motivo o código dos módulos pode existir em branches/PRs sem aparecer na aplicação publicada a partir de main.

## 7. Segurança e pendências
O Security Advisor actual apresenta 12 avisos de funções SECURITY DEFINER executáveis por authenticated e 1 aviso de protecção contra palavras-passe comprometidas desactivada. São avisos de âmbito geral; não foram alterados nesta tarefa. A função de convite usa JWT e verificação server-side, mas isso não substitui a revisão integral de RLS e permissões.

## 8. Decisão e próximos passos
1. Não reaplicar OT-032.
2. Não fundir #80 e #81. Usar #81 como base de revisão, recuperar apenas alterações específicas de #80 se houver vantagem comprovada.
3. Preparar uma branch consolidada com os dois módulos e alterações mínimas do index, depois de revisão linha a linha.
4. Antes de qualquer merge, testar preview com sessão autenticada: carregamento dos scripts, permissões, criação/edição/leitura por unidade, validação de convites, Psicologia (clínica, utente, serviço, agenda, avaliação, plano, sessão e consentimento) e regressão do motor documental/PDF.
5. RH completo requer desenho e aprovação de estrutura própria, com segregação por organização/unidade, RLS/FORCE RLS, trilho de auditoria, documentos e permissões. Não declarar RH completo com base no directório de profissionais.
6. Manter PR em Draft e sem merge até os testes passarem. Não fazer deploy de produção nem executar novas migrações sem revisão e aprovação específica.

## 9. Operações efectuadas
Apenas consultas read-only ao Supabase e leitura de ficheiros/PRs no GitHub. Nenhuma escrita no Supabase, nenhuma alteração de dados, nenhum merge e nenhum deploy.
