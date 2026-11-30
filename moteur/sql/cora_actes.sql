-- @id: cora_actes
-- Actes des séjours de la population (date de réalisation, lien intervention)
select
    s.no_sejour iep,
    a.id_acte,
    a.code_acte,
    a.date_acte,
    a.heure_acte,
    a.no_intervention_ccam,
    a.phase_acte,
    u.code_unite uf_executante
from cora_rec.tb_acte a
    inner join cora_rec.tb_sejour s
        on s.id_sejour = a.id_sejour
    left join cora_rec.tb_unite u
        on u.id_unite = a.id_unite_exec
where s.no_sejour in (:IEP:)
