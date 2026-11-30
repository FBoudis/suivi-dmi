-- @id: cora_sejour_rss
-- Séjour, RSS (GHM, DP, DR), RUM et mouvements (une ligne par mouvement)
SELECT DISTINCT
    p.ipp_patient ipp,
    s.no_sejour iep,
    s.date_entree,
    s.date_sortie,
    rss.id_rss rss,
    rss.code_cmd || rss.code_ghm ghm,
    rss.dp_retenu dp_rss,
    rss.dr_retenu dr_rss,
    rss.date_debut date_debut_rss,
    rss.date_fin date_fin_rss,
    rss.id_rss || CASE WHEN rum.chrono < 10 THEN '0' || rum.chrono ELSE TO_CHAR(rum.chrono) END rum,
    rum.chrono,
    m.date_debut_mvt,
    m.date_fin_mvt,
    u.code_unite
FROM cora_rec.tb_patient p
    inner join cora_rec.tb_sejour s
        on s.id_patient = p.id_patient
    inner join cora_rec.tb_mvt m
        on m.id_sejour = s.id_sejour
    inner join cora_rec.tb_synth_rss rss
        on rss.id_rss = m.id_rss
    inner join cora_rec.tb_mvt_rum m_rum
        on m_rum.id_mvt = m.id_mvt
    inner join cora_rec.tb_synth_rum rum
        on rum.id_rum = m_rum.id_rum
    inner join cora_rec.tb_unite u
        on u.id_unite = m.id_unite_pmsi
WHERE s.no_sejour in (:IEP:)
