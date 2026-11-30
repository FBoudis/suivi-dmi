-- @id: cora_lpp
-- Toutes les lignes LPP (DMI en sus) des séjours de la population
select
    s.no_sejour iep,
    l.id_lpp,
    l.code_lpp,
    n.lib_lpp,
    l.date_consommation,
    l.heure_consommation,
    l.qte_lpp,
    l.prix_achat,
    l.prix_vente,
    l.facturable,
    u.code_unite uf_lpp
from cora_rec.tb_lpp l
    inner join cora_rec.tb_sejour s
        on s.id_sejour = l.id_sejour
    left join cora_rec.tb_unite u
        on u.id_unite = l.id_unite
    left join (
        select code_lpp, max(lib_lpp) lib_lpp
        from cora_ccam.lpp
        group by code_lpp
    ) n
        on n.code_lpp = l.code_lpp
where s.no_sejour in (:IEP:)
