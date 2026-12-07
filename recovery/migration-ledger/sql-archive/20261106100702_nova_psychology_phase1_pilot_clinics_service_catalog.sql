
with org as (
  select '116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid as id
), created_clinics as (
  insert into psychology.clinics
    (organization_id, facility_id, department_id, clinic_code, name, operating_mode, timezone, created_by)
  select org.id, null, null, 'NOVA-PSY-IND-TEST',
         'NOVA Psychology & Development — Clínica Independente (Teste)',
         'independent_clinic', 'Africa/Luanda',
         'd3f80ad8-1ed2-47f2-9e36-a8100b1fd714'::uuid
  from org
  on conflict (organization_id, clinic_code) do update
    set name=excluded.name, operating_mode=excluded.operating_mode
  returning id, organization_id, clinic_code
), hospital_clinic as (
  insert into psychology.clinics
    (organization_id, facility_id, department_id, clinic_code, name, operating_mode, timezone, created_by)
  select '116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'::uuid,
         'e29a7e6e-70ae-42b8-b7d6-0334fe532e9b'::uuid,
         'ecc6c1a9-1576-4b03-8901-5a21fc7e94da'::uuid,
         'NOVA-PSY-HOSP-TEST',
         'NOVA Psychology & Development — Departamento Hospitalar (Teste)',
         'hospital_department', 'Africa/Luanda',
         'd3f80ad8-1ed2-47f2-9e36-a8100b1fd714'::uuid
  on conflict (organization_id, clinic_code) do update
    set name=excluded.name, operating_mode=excluded.operating_mode,
        facility_id=excluded.facility_id, department_id=excluded.department_id
  returning id, organization_id, clinic_code
), all_clinics as (
  select id, organization_id from created_clinics
  union all
  select id, organization_id from hospital_clinic
), service_seed(service_code,name,category,description,min_age_months,max_age_months,duration_minutes) as (
  values
  ('PSY-001','Avaliação psicológica infantil','clinical_psychology','Entrevista clínica e avaliação psicológica adaptada à infância',0,155,60),
  ('PSY-002','Psicologia clínica para adolescentes','clinical_psychology','Avaliação e acompanhamento psicológico de adolescentes',144,227,50),
  ('PSY-003','Acompanhamento psicológico familiar','family_guidance','Sessões de apoio e orientação familiar',0,227,60),
  ('PSY-004','Orientação parental','family_guidance','Orientação aos cuidadores e competências parentais',0,155,50),
  ('DEV-001','Avaliação do desenvolvimento infantil','child_development','Avaliação global do desenvolvimento e competências funcionais',0,96,60),
  ('NEU-001','Avaliação neuropsicológica','neuropsychology','Avaliação de atenção, memória e funções executivas',48,227,90),
  ('NEU-002','Estimulação cognitiva','neuropsychology','Atividades estruturadas de estimulação cognitiva',24,227,45),
  ('FAL-001','Avaliação de fala e linguagem','speech_language','Avaliação da linguagem compreensiva, expressiva e articulação',12,227,60),
  ('FAL-002','Terapia da fala e linguagem','speech_language','Intervenção individual em fala, linguagem e comunicação',12,227,45),
  ('FAL-003','Comunicação funcional e alternativa','speech_language','Intervenção em comunicação funcional e recursos aumentativos quando indicados',12,155,45),
  ('TO-001','Avaliação de terapia ocupacional','occupational_therapy','Avaliação de autonomia, coordenação e perfil sensorial',12,155,60),
  ('TO-002','Terapia ocupacional','occupational_therapy','Intervenção em autonomia e competências funcionais',12,155,45),
  ('TO-003','Regulação e integração sensorial','occupational_therapy','Atividades individualizadas de regulação e processamento sensorial',12,155,45),
  ('INT-001','Intervenção precoce','early_intervention','Acompanhamento interdisciplinar precoce da criança',0,72,50),
  ('INT-002','Terapia pelo brincar','behavioral_intervention','Intervenção terapêutica mediada pelo brincar',18,120,45),
  ('INT-003','Intervenção comportamental individualizada','behavioral_intervention','Plano de intervenção baseado na avaliação funcional e metas individualizadas',18,155,50),
  ('PSM-001','Psicomotricidade','psychomotor','Desenvolvimento de competências motoras e coordenação',24,155,45),
  ('PED-001','Avaliação psicopedagógica','psychopedagogy','Avaliação de competências e dificuldades de aprendizagem',48,215,60),
  ('PED-002','Apoio às dificuldades de aprendizagem','psychopedagogy','Acompanhamento em leitura, escrita e matemática',60,215,45),
  ('SOC-001','Competências sociais e emocionais','social_skills','Treino de interação, autorregulação e competências sociais',36,215,50),
  ('ESC-001','Preparação para a escola','child_development','Programa de competências de prontidão escolar',36,96,45),
  ('FAM-001','Reunião de acompanhamento com a família','family_guidance','Revisão de objetivos, orientações e evolução com cuidadores',0,155,45),
  ('MUL-001','Reunião multidisciplinar de caso','other','Coordenação entre profissionais envolvidos no plano terapêutico',0,227,45),
  ('ESC-002','Articulação com escola','other','Contacto e reunião com escola mediante consentimento válido',36,215,45)
)
insert into psychology.services
  (organization_id, clinic_id, service_code, name, category, description,
   min_age_months, max_age_months, duration_minutes, currency, requires_guardian, status,
   created_by)
select c.organization_id, c.id, s.service_code, s.name, s.category, s.description,
       s.min_age_months, s.max_age_months, s.duration_minutes, 'AOA', true, 'active',
       'd3f80ad8-1ed2-47f2-9e36-a8100b1fd714'::uuid
from all_clinics c cross join service_seed s
on conflict (clinic_id, service_code) do nothing;

select c.clinic_code, c.name, c.operating_mode, count(s.id) as active_services
from psychology.clinics c
left join psychology.services s on s.clinic_id=c.id and s.status='active'
where c.organization_id='116dfb29-ec22-4aef-9eb3-cc5f5cd064eb'
  and c.clinic_code in ('NOVA-PSY-IND-TEST','NOVA-PSY-HOSP-TEST')
group by c.id, c.clinic_code, c.name, c.operating_mode
order by c.clinic_code;
