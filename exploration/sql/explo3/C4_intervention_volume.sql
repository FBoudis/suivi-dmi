-- C4. Données bloc dans CORA (TB_INTERVENTION) : volumétrie par année
select
    to_char(date_intervention, 'YYYY') annee,
    count(*) nb_interventions,
    count(no_intervention_ccam) nb_avec_no_interv_ccam,
    count(bloc) nb_avec_bloc,
    count(classe_contam) nb_avec_classe_contam,
    count(score_asa) nb_avec_asa
from cora_rec.tb_intervention
group by to_char(date_intervention, 'YYYY')
order by annee
