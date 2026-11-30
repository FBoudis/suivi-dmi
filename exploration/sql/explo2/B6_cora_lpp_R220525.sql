-- B6. Lignes LPP portant la référence R220525 : volumétrie et complétude par année
select
    l.code_lpp,
    l.code_article_fournisseur,
    l.id_lpp_statut,
    to_char(l.date_consommation, 'YYYY') annee,
    count(*) nb_lignes,
    count(distinct l.id_sejour) nb_sejours,
    count(l.num_lot) nb_avec_lot,
    count(l.no_intervention_ccam) nb_avec_no_interv,
    count(l.lib_indication) nb_avec_indication,
    count(l.date_consommation) nb_avec_date_conso,
    sum(l.qte_lpp) qte_totale
from cora_rec.tb_lpp l
where upper(l.code_article_fournisseur) like '%R220525%'
group by l.code_lpp, l.code_article_fournisseur, l.id_lpp_statut,
         to_char(l.date_consommation, 'YYYY')
order by annee, code_lpp
