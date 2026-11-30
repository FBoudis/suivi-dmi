-- C2. Codes articles les plus fréquents depuis 2024 (format des codes)
select *
from (
    select code_lpp, code_article_fournisseur, count(*) nb_lignes
    from cora_rec.tb_lpp
    where date_consommation >= to_date('01/01/2024', 'DD/MM/YYYY')
    group by code_lpp, code_article_fournisseur
    order by nb_lignes desc
)
where rownum <= 100
