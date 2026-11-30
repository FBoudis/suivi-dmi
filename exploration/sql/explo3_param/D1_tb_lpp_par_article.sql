-- D1. Lignes TB_LPP pour les articles du catalogue repérés (TYRX) : volumétrie par année
select
    l.id_article_fournisseur,
    l.code_lpp,
    l.code_article_fournisseur,
    l.id_lpp_statut,
    to_char(l.date_consommation, 'YYYY') annee,
    count(*) nb_lignes,
    count(distinct l.id_sejour) nb_sejours,
    count(l.num_lot) nb_avec_lot,
    count(l.no_intervention_ccam) nb_avec_no_interv,
    count(l.lib_indication) nb_avec_indication
from cora_rec.tb_lpp l
where l.id_article_fournisseur in (:ID_ARTICLE:)
group by l.id_article_fournisseur, l.code_lpp, l.code_article_fournisseur,
         l.id_lpp_statut, to_char(l.date_consommation, 'YYYY')
order by annee
