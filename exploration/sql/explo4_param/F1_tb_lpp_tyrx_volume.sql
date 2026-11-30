-- F1. Lignes TB_LPP des codes LPP TYRX : volumétrie par année
select
    code_lpp,
    to_char(date_consommation, 'YYYY') annee,
    count(*) nb_lignes,
    count(distinct id_sejour) nb_sejours,
    sum(qte_lpp) qte_totale,
    count(date_consommation) nb_avec_date
from cora_rec.tb_lpp
where code_lpp in (:CODE_LPP:)
group by code_lpp, to_char(date_consommation, 'YYYY')
order by annee, code_lpp
