# OT-031 / OT-033 — Arquitectura territorial nacional (rascunho)

## Estado
Documento de arquitectura para revisão. **Não é uma migração e não deve ser executado como SQL.** Nenhuma alteração foi aplicada ao Supabase nem ao index.html.

## Objectivo
Adicionar navegação territorial de Angola — Nacional → Província → Município → Comuna → Unidade de Saúde — e painéis nacionais/provinciais com indicadores agregados, sem substituir `core.organizations`, `core.facilities` ou `core.departments`, nem quebrar o isolamento institucional.

## Base legal e estatística validada
- Lei n.º 14/24, de 5 de Setembro, Diário da República, I Série n.º 171, artigos 2.º e 3.º: 21 províncias, 326 municípios e 378 comunas.
- Resultados Definitivos do RGPH/Censo 2024 do INE: os quadros foram ajustados à nova DPA de 21 províncias; os dados demográficos devem conservar o ano de referência, a fonte e a metodologia.
- Decreto Presidencial n.º 95/25, de 9 de Maio: classificação das comunas; deve ser usado na validação dos códigos e nomes de comunas.
- Portal do INE Censo 2024 disponibiliza quadros anexos e ficheiros provinciais; importar apenas após validação dos ficheiros oficiais e das respectivas versões.

Fontes:
- https://mat.gov.ao/media/uploads/Lei_14_24_de_5_de_Setembro_Cunene_405a791997.pdf
- https://censo2024.ine.gov.ao/Relatorio_Resultados_Definitivos_Censo.pdf
- https://files.lex.ao/presidente-da-republica/2025/decreto-presidencial-n-o-95-25-de-09-de-maio/download/decreto-presidencial-n-o-95-25-de-09-de-maio_presidente-da-republica_lex-ao.pdf
- https://censo2024.ine.gov.ao/

## Catálogo das 21 províncias e sedes (Lei 14/24)
| Código proposto | Província | Sede legal |
|---|---|---|
| AO-CAB | Cabinda | Cabinda |
| AO-ZAI | Zaire | Mbanza Kongo |
| AO-UIG | Uíge | Uíge |
| AO-BGO | Bengo | Dande |
| AO-LUA | Luanda | Ingombota |
| AO-IBG | Icolo e Bengo | Catete |
| AO-CNO | Cuanza-Norte | Cazengo |
| AO-CSU | Cuanza-Sul | Sumbe |
| AO-MAL | Malanje | Malanje |
| AO-LNO | Lunda-Norte | Dundo |
| AO-LSU | Lunda-Sul | Saurimo |
| AO-MOX | Moxico | Luena |
| AO-MXL | Moxico Leste | Cazombo |
| AO-BIE | Bié | Cuito |
| AO-HUA | Huambo | Huambo |
| AO-BEN | Benguela | Benguela |
| AO-NAM | Namibe | Moçâmedes |
| AO-HUI | Huíla | Lubango |
| AO-CUN | Cunene | Cuanhama |
| AO-CUB | Cubango | Menongue |
| AO-CND | Cuando | Mavinga |

Nota: códigos acima são identificadores internos propostos, não códigos oficiais publicados. A sede deve guardar também a designação legal exacta; por exemplo, a sede do Cunene consta como Cuanhama na Lei.

## Auditoria read-only do projecto oficial
Projecto Supabase: `kpeoczaqxucumgunfweq` (PostgreSQL 17.11).
- `territory` não existe ainda como schema/tabelas (inventário consultado).
- `core.organizations`: 2 registos; `core.facilities`: 2 registos; `core.departments`: 13 registos.
- As duas unidades existentes são registos de teste, de organizações diferentes. Não são a rede real nacional e não devem ser convertidas em dados oficiais.
- `core.facilities` já tem `id`, `organization_id`, `name`, `facility_code`, `facility_type`, `country_code`, `address` JSONB e `status`.
- `core.departments` já liga `organization_id` e `facility_id`.
- RLS e FORCE RLS estão activos em `core.facilities`, `core.organizations`, `core.departments`, `core.organization_memberships` e `core.user_facilities`.
- As políticas de leitura de unidades/departamentos estão limitadas à pertença à organização; gestão exige permissões institucionais.
- Não foi identificado schema territorial existente. Não se deve criar uma segunda tabela autoritativa de instalações sem necessidade.

## Modelo de dados proposto (aditivo)
1. `territory.data_sources`: fonte, URL, tipo de documento, versão, data de publicação, validade, data de importação, hash e responsável pela validação.
2. `territory.provinces`: código interno estável, nome, sede legal, geometria opcional, vigência e referência à fonte.
3. `territory.municipalities`: código estável, province_id, nome, sede quando validada, vigência e fonte.
4. `territory.communes`: código estável, municipality_id, nome, sede quando validada, classificação e fonte.
5. `territory.facility_locations`: tabela de associação 1:1 a `core.facilities.id`; guarda município/comuna e estado de validação territorial. O nome, tipo, organização e estado operacional continuam a ser lidos da unidade original em `core.facilities`. Não duplica o cadastro institucional.
6. `territory.territorial_indicators`: valores agregados com território, indicador, valor, unidade, período, fonte, nível de qualidade e estado de validação.
7. `territory.access_grants`: atribuições explícitas de âmbito nacional/provincial, com utilizador, território, papel funcional, estado, validade, aprovador e trilho de auditoria. Nenhuma atribuição nacional deve ser inferida apenas por email ou pelo acto de seleccionar uma província.

Os nomes e códigos oficiais de municípios/comunas devem ser importados de anexos oficiais validados. Não gerar os 326/378 registos por extrapolação, geocodificação aproximada ou dados de terceiros não verificados.

## Segurança e isolamento
- Catálogos geográficos não sensíveis podem ter leitura autenticada, sem conceder acesso aos dados clínicos.
- A listagem de unidades deve respeitar o âmbito territorial atribuído e a autorização institucional.
- A Sede Nacional recebe apenas metadados de rede e indicadores agregados, através de RPC/read model dedicado e validado; não ganha SELECT geral sobre tabelas clínicas nem sobre dados de todas as organizações.
- Direcções Provinciais só consultam províncias explicitamente atribuídas.
- Utilizadores institucionais continuam sujeitos às políticas RLS actuais e às permissões de organização/unidade.
- Indicadores devem ser agregados, com limiar mínimo de agregação quando necessário para impedir reidentificação. Nunca incluir nomes, BI, contactos, diagnósticos ou processos clínicos identificáveis nos painéis nacionais.
- Todas as atribuições, validações, activaçōes e alterações territoriais devem gerar histórico auditável.
- IA apenas sinaliza tendências e sugere prioridades operacionais; não diagnostica, prescreve nem executa actos clínicos.

## Painel OT-033
- Selector dependente: Província → Município → Comuna → Unidade.
- Cartão territorial: sede, contagens oficiais, área e população com ano/fonte.
- Rede de saúde: unidades por tipo e estado de validação.
- Capacidade: camas, consultas, urgências, bloco e equipamentos, apenas quando houver dados institucionais validados.
- Recursos humanos e farmácia: métricas agregadas, sem informação pessoal.
- Desempenho: consultas, internamentos, ocupação e indicadores por período, sempre com origem e denominador.
- Conectividade: unidades ligadas/offline/sincronização pendente, apenas quando existir telemetria real.
- Valores ausentes: apresentar “Por cadastrar” / “Sem dados validados”; nunca estimar ou inventar números.
- Mapa: usar limites administrativos oficiais versionados; até existir geometria oficial validada, apresentar mapa esquemático sem alegar precisão cartográfica.

## Plano de execução
A. Completar inventário de tabelas/colunas/FKs, funções, permissões, políticas RLS e módulos frontend que lêem unidades.
B. Obter e validar os anexos oficiais para 21/326/378 e o catálogo demográfico do INE; registar versões e hashes.
C. Preparar migração aditiva com constraints, índices, RLS/FORCE RLS, grants mínimos, funções RPC e testes de isolamento.
D. Rever SQL integral, plano de rollback e testes com duas organizações de teste.
E. Confirmar backup/ponto de recuperação recuperável e respectiva data antes de qualquer DDL em produção.
F. Aplicar migração apenas depois de aprovação; importar catálogos validados; ligar o selector ao frontend; testar em PR e ambiente não produtivo quando disponível.
G. Homologar permissões nacionais/provinciais/institucionais, integridade territorial, agregação e ausência de exposição de dados clínicos.

## Bloqueios conhecidos
- Não há confirmação de backup/ponto de recuperação recuperável.
- Não foi possível obter e verificar ainda o ficheiro Excel oficial dos quadros anexos nesta sessão; os nomes/códigos de municípios e comunas não serão semeados até à validação.
- Não existe ambiente Supabase de desenvolvimento confirmado; não criar branch Supabase sem avaliação e aprovação de custos.
- Este documento não altera produção, não cria schema e não concede privilégios.


## Anexo de auditoria técnica complementar — 18/12/2026

### Recursos operacionais já existentes
A leitura do catálogo PostgreSQL identificou componentes que podem alimentar os painéis sem duplicação:
- hospital.professionals e psychology.professionals para profissionais, com atenção à relação entre os registos e à não exposição de dados pessoais.
- hospital.beds, hospital.inpatient_admissions, hospital.emergency_cases e clinical.encounters para capacidade e actividade assistencial agregada.
- pharmacy.stock_locations, pharmacy.stock_lots, pharmacy.stock_movements e pharmacy.stock_transfers para logística e stock.
- hospital.fixed_assets, clinical.diagnostic_equipment e clinical.diagnostic_equipment_interfaces para inventário, manutenção e estado de integração.
- hospital.maintenance_requests, hospital.maintenance_work_orders e eventos associados para manutenção operacional.

Estas tabelas já contêm ligações a organização/unidade. Não foi identificada uma coluna territorial normalizada (província/município/comuna) em core.facilities; o campo address é JSONB e não deve ser tratado como catálogo territorial fiável sem normalização e validação.

### Revisão inicial das 12 funções SECURITY DEFINER assinaladas
Foi feita leitura de definições e ACLs, sem alterar privilégios:
- As 12 funções estão executáveis por authenticated; nenhuma das 12 está executável por anon.
- As funções de farmácia api_pharmacy_create_inventory_count, api_pharmacy_finalize_inventory_count, api_pharmacy_get_inventory_count e api_pharmacy_record_inventory_count_item delegam em funções internas do schema pharmacy. As funções internas consultadas não concedem EXECUTE directo a authenticated; verificam autenticação, permissão de stock e acesso à unidade/departamento. A função de criação também impede contagens simultâneas no mesmo local; a finalização bloqueia se o saldo mudou durante a contagem.
- api_pharmacy_create_transfer, api_pharmacy_dispatch_transfer, api_pharmacy_receive_transfer_item e api_pharmacy_list_transfers contêm verificações explícitas de autenticação, permissão e acesso aos locais de origem/destino; a recepção valida quantidades em trânsito.
- api_get_issued_document_pdf e api_list_accessible_issued_documents_with_pdf verificam pertença à organização e autorização de leitura/emissão do documento. A segunda função devolve conteúdo snapshot e identificador de paciente, pelo que continua a exigir testes de autorização e minimização de dados.
- api_can_manage_patient_allergies verifica a existência do paciente na organização e a permissão clinical.write; devolve booleano e não concede acesso ao registo clínico.
- api_accounting_sync_operational_sources exige autenticação e controlo de rotação de palavra-passe, mas delega em accounting.sync_operational_sources_internal. A revisão da função interna e dos limites temporais ainda é necessária antes de concluir a avaliação.
- Todas as funções consultadas têm search_path configurado; não foi identificado EXECUTE por anon nas 12.

**Conclusão provisória:** o aviso do Security Advisor é real e deve permanecer aberto até revisão integral das funções internas, testes negativos de isolamento entre organizações/unidades e decisão documentada sobre cada concessão. Não se recomenda revogar EXECUTE em bloco, pois isso pode interromper os fluxos de documentos, contabilidade e farmácia. Não foi feita qualquer alteração de permissões.

### Controlos pendentes antes da implementação
1. Rever integralmente accounting.sync_operational_sources_internal e confirmar limites de datas, permissões e isolamento.
2. Executar testes negativos com utilizadores de organizações/unidades distintas para as 12 funções.
3. Confirmar os privilégios efectivos e a cadeia de chamadas das funções internas de documentos, alergias e contabilidade.
4. Obter backup/ponto de recuperação recuperável e confirmar o procedimento de restauro.
5. Validar os anexos oficiais do INE/MAT para municípios e comunas.

### Estado desta etapa
Auditoria exclusivamente de leitura. Não foram executados DDL, DML, alterações de RLS/GRANT, migrações, deploys ou alterações no frontend. A migração territorial permanece bloqueada até os controlos acima estarem concluídos.
