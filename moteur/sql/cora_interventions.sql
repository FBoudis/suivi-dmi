-- @id: cora_interventions
-- Interventions au bloc des séjours de la population
select
    s.no_sejour iep,
    i.id_intervention,
    i.no_intervention,
    i.no_intervention_ccam,
    i.date_intervention,
    i.entree_en_salle,
    i.debut_intervention,
    i.fin_intervention,
    i.sortie_en_salle,
    i.salle,
    i.type_intervention,
    i.classe_contam,
    i.score_asa,
    u.code_unite uf_executante
from cora_rec.tb_intervention i
    inner join cora_rec.tb_sejour s
        on s.id_sejour = i.id_sejour
    left join cora_rec.tb_unite u
        on u.id_unite = i.id_uf_executante
where s.no_sejour in (:IEP:)
