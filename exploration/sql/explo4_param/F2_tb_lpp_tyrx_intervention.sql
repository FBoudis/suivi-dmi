-- F2. Rattachement LPP TYRX -> intervention bloc (même séjour, écart en jours)
select
    trunc(i.date_intervention) - trunc(l.date_consommation) ecart_jours,
    count(*) nb,
    count(distinct l.id_sejour) nb_sejours
from cora_rec.tb_lpp l
    inner join cora_rec.tb_intervention i
        on i.id_sejour = l.id_sejour
where l.code_lpp in (:CODE_LPP:)
  and abs(trunc(i.date_intervention) - trunc(l.date_consommation)) <= 3
group by trunc(i.date_intervention) - trunc(l.date_consommation)
order by ecart_jours
