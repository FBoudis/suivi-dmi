-- B7. Repérage par libellé dans l'historique (au cas où R220525 n'est pas le code article)
select
    code_lpp,
    code_article_fournisseur,
    descr,
    count(*) nb_lignes
from cora_rec.tb_hist_lpp
where regexp_like(descr, 'tyr ?-?x|treillis|antibact|R220525', 'i')
group by code_lpp, code_article_fournisseur, descr
order by nb_lignes desc
