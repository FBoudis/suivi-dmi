-- B8. Lien LPP -> acte CCAM par NO_INTERVENTION_CCAM (et même séjour)
--     codes CCAM rencontrés et écart en jours entre consommation et acte
select
    a.code_acte,
    trunc(a.date_acte) - trunc(l.date_consommation) ecart_jours,
    count(*) nb,
    count(distinct l.id_sejour) nb_sejours
from cora_rec.tb_lpp l
    inner join cora_rec.tb_acte a
        on a.no_intervention_ccam = l.no_intervention_ccam
       and a.id_sejour = l.id_sejour
where upper(l.code_article_fournisseur) like '%R220525%'
group by a.code_acte, trunc(a.date_acte) - trunc(l.date_consommation)
order by nb desc
