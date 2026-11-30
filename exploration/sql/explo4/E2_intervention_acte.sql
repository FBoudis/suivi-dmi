-- E2. Lien intervention bloc -> actes CCAM par NO_INTERVENTION_CCAM (depuis 2024)
select
    case when exists (
        select 1 from cora_rec.tb_acte a
        where a.no_intervention_ccam = i.no_intervention_ccam
          and a.id_sejour = i.id_sejour
    ) then 'avec acte lié' else 'sans acte lié' end lien,
    count(*) nb_interventions
from cora_rec.tb_intervention i
where i.date_intervention >= to_date('01/01/2024', 'DD/MM/YYYY')
  and i.no_intervention_ccam is not null
group by case when exists (
        select 1 from cora_rec.tb_acte a
        where a.no_intervention_ccam = i.no_intervention_ccam
          and a.id_sejour = i.id_sejour
    ) then 'avec acte lié' else 'sans acte lié' end
