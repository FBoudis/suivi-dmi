-- A5. Idem pour le mot "LPP" (traçabilité structurée dans un type de doc ?)
select ee.type_doc, count(distinct ee.id_entrepot) nb_doc
from EDBM_EDS.EHOP_ENTREPOT ee
  inner join EDBM_EDS.EHOP_TEXTE et on ee.id_entrepot = et.id_entrepot
where contains(et.texte, 'LPP') > 0
  and et.contexte = 'texte'
  and et.certitude = '1'
  and et.rang_contexte = '1'
group by ee.type_doc
order by nb_doc desc
