-- F3. Actes CCAM du même séjour et du même jour que la pose TYRX, avec indicateur classant
select
    a.code_acte,
    c.classant,
    c.libelle,
    count(*) nb,
    count(distinct l.id_sejour) nb_sejours
from cora_rec.tb_lpp l
    inner join cora_rec.tb_acte a
        on a.id_sejour = l.id_sejour
       and trunc(a.date_acte) = trunc(l.date_consommation)
    left join (select code_acte, max(classant) classant, max(libelle) libelle
               from cora_rec.cdam group by code_acte) c
        on c.code_acte = a.code_acte
where l.code_lpp in (:CODE_LPP:)
group by a.code_acte, c.classant, c.libelle
order by nb desc
