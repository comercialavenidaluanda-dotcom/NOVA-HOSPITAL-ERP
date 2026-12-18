# OT-020 — Catálogo-base de materiais hospitalares e institucionais

## Objectivo

Disponibilizar um catálogo único de referência para pesquisar e classificar os artigos usados pela instituição, mantendo os stocks especializados nos respectivos módulos. O catálogo não cria saldos: um artigo só passa a ter stock depois de uma recepção/movimento autorizado.

## Regras de classificação (obrigatórias)

Cada artigo deve ter uma classe de destino:
- `general_stock`: consumíveis e materiais comuns.
- `pharmacy`: medicamentos, comprimidos, cápsulas, xaropes, injectáveis, soros e soluções de perfusão. O registo e stock continuam no módulo Farmácia.
- `diagnostic_inventory`: reagentes, calibradores, controlos, kits e consumíveis específicos de laboratório/imagiologia. Mantêm-se no Inventário de Diagnóstico.
- `fixed_asset`: equipamentos e bens duradouros, incluindo equipamento médico, mobiliário, computadores, servidores, impressoras e equipamentos de climatização. Após recepção são registados no Património.
- `service`: serviços contratados, sem saldo de stock.

Uma linha de compra deve ser classificada antes da recepção. Não duplicar medicamentos, reagentes ou bens patrimoniais no armazém geral.

## Catálogo inicial sugerido

### 1. Material clínico e consumíveis assistenciais — stock geral
- Compressas esterilizadas e não esterilizadas; ligaduras; adesivo médico; algodão; pensos e apósitos.
- Luvas de procedimento; máscaras cirúrgicas; batas descartáveis; toucas; cobre-pés; aventais.
- Seringas e agulhas de uso geral; cateteres periféricos; sistemas de perfusão; extensões; torneiras de três vias.
- Contentores para corto-perfurantes; sacos para resíduos hospitalares; recipientes para amostras vazios.
- Copos de colheita, frascos e tubos vazios não associados a reagentes.
- Campos descartáveis, resguardos, lençóis descartáveis e kits de penso.
- Termómetros descartáveis, eléctrodos e acessórios de monitorização de uso corrente.

### 2. Medicamentos e soluções — encaminhar para Farmácia
- Comprimidos, cápsulas, drageias e saquetas.
- Xaropes, suspensões, gotas e soluções orais.
- Ampolas, frascos injectáveis e medicamentos para perfusão.
- Soros e soluções intravenosas: cloreto de sódio, glucose, Ringer e outras soluções autorizadas.
- Anti-sépticos e soluções medicamentosas quando classificados como medicamento.
- Vacinas e produtos sujeitos a cadeia de frio.

**Campos específicos da Farmácia:** princípio activo, nome comercial, forma farmacêutica, dosagem/concentração, via de administração, código, lote, validade, condições de conservação e requisitos legais. Não criar stock farmacêutico neste catálogo geral.

### 3. Laboratório e imagiologia — encaminhar para Inventário de Diagnóstico
- Reagentes, kits, calibradores e controlos.
- Tubos de colheita com aditivos, meios de cultura e lâminas.
- Ponteiras, cuvetes, placas, copos e consumíveis próprios de analisadores.
- Filmes, papel térmico e acessórios específicos de equipamentos de imagiologia.
- Consumíveis de colheita e processamento específicos do laboratório.

### 4. Higiene, limpeza e desinfecção
- Detergentes, desengordurantes e produtos de limpeza de superfícies.
- Desinfectantes de superfícies e equipamentos; álcool e soluções de limpeza.
- Sabonete líquido, gel de mãos, papel higiénico e toalhetes.
- Esfregonas, baldes, vassouras, rodos, escovas e panos.
- Sacos de lixo por cor/tipo, contentores e dispensadores.
- Produtos de lavandaria e tratamento de roupa.

Produtos químicos devem ter ficha de dados de segurança, concentração, compatibilidade, validade e regras de armazenamento quando aplicável.

### 5. Rouparia, lavandaria e hotelaria
- Lençóis, fronhas, cobertores, mantas e colchas.
- Toalhas, resguardos reutilizáveis e cortinas.
- Pijamas hospitalares, batas, uniformes e fardamento.
- Calçado profissional e equipamento têxtil de protecção.
- Tabuleiros, loiça, copos, talheres e utensílios de copa.

### 6. Material de escritório e expediente
- Papel A4/A3, envelopes, pastas, dossiers e separadores.
- Cadernos, blocos, livros de registo e etiquetas.
- Canetas, lápis, marcadores, borrachas e correctores.
- Agrafadores, agrafos, furadores, clips, molas e tesouras.
- Toners, tinteiros, fitas e rolos de impressão.
- Carimbos, material de arquivo e consumíveis de encadernação.

### 7. Informática e telecomunicações
**Consumíveis de stock geral:**
- Cabos de rede, patch cords, conectores RJ45 e fichas.
- Cabos HDMI/USB, adaptadores, extensões e carregadores normalizados.
- Ratos, teclados, tapetes, auscultadores e webcams de substituição.
- Toners, tinteiros, etiquetas e rolos térmicos.
- Pilhas, baterias substituíveis, UPS batteries e suportes pequenos.

**Bens patrimoniais:**
- Computadores, portáteis, monitores, servidores e unidades de armazenamento.
- Impressoras, scanners, fotocopiadoras, UPS completos e bastidores.
- Switches, routers, access points, telefones IP e sistemas de videoconferência.

Equipamentos informáticos duradouros devem ser registados no Património, com número de série, garantia, utilizador e localização.

### 8. Electricidade, canalização e instalações
- Lâmpadas, tubos LED, arrancadores, interruptores e tomadas.
- Disjuntores, fusíveis, cabos eléctricos, fichas e conectores.
- Torneiras, sifões, vedantes, tubos, uniões e válvulas.
- Fechaduras, dobradiças, parafusos, buchas e ferragens.
- Filtros, correias, lubrificantes e pequenas peças de climatização.
- Materiais de pintura, reparação e acabamento.

### 9. Peças e consumíveis de manutenção
- Rolamentos, correias, juntas, filtros e vedantes.
- Parafusos, porcas, anilhas, abraçadeiras e suportes.
- Óleos, massas lubrificantes e sprays técnicos.
- Ferramentas manuais e acessórios de oficina.
- Consumíveis de soldadura e materiais de reparação.

Peças consumidas numa ordem de manutenção devem ficar ligadas à ordem, ao equipamento e ao técnico responsável.

### 10. Equipamento médico e mobiliário — encaminhar para Património
- Monitores multiparamétricos, oxímetros, bombas de infusão e seringas perfusoras.
- Electrocardiógrafos, desfibrilhadores, aspiradores e ventiladores.
- Camas hospitalares, macas, cadeiras de rodas e marquesas.
- Mesas de observação, armários clínicos e carros de emergência.
- Autoclaves, frigoríficos clínicos e equipamentos de esterilização.
- Equipamentos de laboratório, imagiologia e fisioterapia.

Acessórios descartáveis destes equipamentos podem ser stock geral ou inventário de diagnóstico, conforme a utilização.

### 11. Segurança, protecção e emergência
- Extintores e sinalética (bens controlados conforme durabilidade).
- Coletes, capacetes, óculos, protectores auriculares e luvas técnicas.
- Lanternas, pilhas, cones, fitas de isolamento e kits de emergência.
- Material de evacuação e primeiros socorros não medicamentoso.

### 12. Alimentação e copa
- Água engarrafada e produtos alimentares de consumo institucional.
- Embalagens, guardanapos, película, papel de alumínio e descartáveis.
- Detergentes e acessórios de copa.
- Utensílios e pequenos equipamentos de cozinha; equipamentos duradouros seguem para Património.

## Botões e acções da interface

### Cabeçalho do catálogo
- **Adicionar novo artigo** — abre formulário de artigo com classe de destino obrigatória.
- **Adicionar categoria** — cria subcategoria institucional, mediante permissão.
- **Ler código de barras** — pesquisa artigo existente ou inicia registo com código preenchido.
- **Importar catálogo (CSV/XLSX)** — pré-visualiza, valida duplicados e pede confirmação antes de gravar.
- **Exportar catálogo** — exporta apenas artigos abrangidos pelas permissões do utilizador.
- **Actualizar** — recarrega catálogo e filtros.

### Acções de armazém
- **Criar armazém/localização**.
- **Registar entrada/recepção** — preferencialmente a partir de recepção de compra aprovada.
- **Criar requisição interna**.
- **Registar saída/entrega**.
- **Transferir entre armazéns/unidades**.
- **Inventário físico**.
- **Registar ajuste** — exige motivo e autorização; nunca altera/apaga movimentos antigos.
- **Ver ficha e histórico**.
- **Imprimir ficha / gerar PDF**.

### Formulário de novo artigo

Campos comuns:
- Código interno/SKU (gerado ou introduzido, único por organização).
- Código de barras (opcional, único quando preenchido).
- Designação e descrição.
- Categoria e subcategoria.
- Classe de destino obrigatória (stock geral, Farmácia, Diagnóstico, Património ou Serviço).
- Unidade de medida (unidade, caixa, pacote, frasco, ampola, rolo, litro, kg, par, conjunto, etc.).
- Fabricante/marca e referência do fabricante.
- Especificação técnica e imagem (opcional).
- Stock mínimo/máximo e ponto de reposição, apenas para artigos de stock.
- Controlo por lote, série e validade, conforme o tipo de artigo.
- Condições de conservação e alertas.
- Estado activo/inactivo e motivo de desactivação.

Campos adicionais por classe:
- Farmácia: campos farmacêuticos e validação por profissional autorizado.
- Diagnóstico: tipo de reagente/consumível, equipamento compatível, lote e validade.
- Património: tipo de activo, fabricante, modelo, série, garantia e vida útil; o registo patrimonial final é feito na recepção.
- Serviço: unidade de contratação, fornecedor e condições, sem quantidade de stock.

## Comportamento e controlos

- Pesquisa por código, código de barras, nome, marca, categoria e fabricante.
- Filtros por categoria, classe de destino, unidade, armazém, estado e artigos abaixo do mínimo.
- Aviso de possível duplicado antes de criar um novo artigo.
- SKU único por organização; código de barras não pode ser duplicado dentro da organização.
- Não permitir saldo negativo.
- Lotes/validade obrigatórios para artigos que os exijam.
- Movimentos imutáveis: erros corrigidos por movimento compensatório com motivo e autorização.
- RLS por organização, unidade e departamento; permissões separadas para criar catálogo, aprovar, receber, movimentar e ajustar.
- Os botões devem ficar ocultos ou desactivados quando o utilizador não tiver a permissão correspondente.
- Todos os documentos devem usar o motor documental partilhado: guardar, pré-visualizar e gerar/descarregar PDF.

## Nota de implementação

Este documento é a proposta de catálogo e comportamento da OT-020. Não representa produtos inseridos na base de dados nem saldos existentes. Antes de aplicar a migração, validar nomes, unidades de medida, categorias, classes de destino, permissões, RPC transaccionais e RLS. Não aplicar DDL em produção nesta fase.
