-- C1. TB_LPP est-elle alimentée ? Volumétrie et complétude par année
select
    to_char(coalesce(date_consommation, date_creat), 'YYYY') annee,
    count(*) nb_lignes,
    count(distinct id_sejour) nb_sejours,
    count(distinct code_lpp) nb_codes_lpp,
    count(code_article_fournisseur) nb_avec_code_article,
    count(id_article_fournisseur) nb_avec_id_article,
    count(num_lot) nb_avec_lot,
    count(no_intervention_ccam) nb_avec_no_interv,
    count(lib_indication) nb_avec_indication,
    count(id_lpp_statut) nb_avec_statut
from cora_rec.tb_lpp
group by to_char(coalesce(date_consommation, date_creat), 'YYYY')
order by annee
