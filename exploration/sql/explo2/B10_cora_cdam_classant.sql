-- B10. Valeurs de CDAM.CLASSANT (indicateur d'acte classant ?)
select classant, count(*) nb
from cora_rec.cdam
group by classant
order by nb desc
