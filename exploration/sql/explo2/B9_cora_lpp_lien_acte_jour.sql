-- B9. Règle de repli : actes CCAM du même séjour et du même jour que la consommation
select
    a.code_acte,
    count(*) nb,
    count(distinct l.id_sejour) nb_sejours
from cora_rec.tb_lpp l
    inner join cora_rec.tb_acte a
        on a.id_sejour = l.id_sejour
       and trunc(a.date_acte) = trunc(l.date_consommation)
where upper(l.code_article_fournisseur) like '%R220525%'
group by a.code_acte
order by nb desc
