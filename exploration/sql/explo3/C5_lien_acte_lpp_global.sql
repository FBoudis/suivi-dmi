-- C5. Le lien LPP -> acte par NO_INTERVENTION_CCAM fonctionne-t-il (tous DMI, depuis 2024) ?
select
    case when exists (
        select 1 from cora_rec.tb_acte a
        where a.no_intervention_ccam = l.no_intervention_ccam
          and a.id_sejour = l.id_sejour
    ) then 'avec acte lié' else 'sans acte lié' end lien,
    count(*) nb_lignes_lpp
from cora_rec.tb_lpp l
where l.date_consommation >= to_date('01/01/2024', 'DD/MM/YYYY')
  and l.no_intervention_ccam is not null
group by case when exists (
        select 1 from cora_rec.tb_acte a
        where a.no_intervention_ccam = l.no_intervention_ccam
          and a.id_sejour = l.id_sejour
    ) then 'avec acte lié' else 'sans acte lié' end
