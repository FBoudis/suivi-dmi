-- @id: cora_lpp_entree
-- Porte d'entrée LPP : séjours ayant consommé un des codes LPP sur la période
select distinct
    s.no_sejour iep
from cora_rec.tb_lpp l
    inner join cora_rec.tb_sejour s
        on s.id_sejour = l.id_sejour
where l.code_lpp in (:CODE_LPP:)
  and l.date_consommation >= :DATE_DEBUT:
  and l.date_consommation <  :DATE_FIN: + 1
