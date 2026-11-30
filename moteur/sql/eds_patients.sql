-- @id: eds_patients
-- Âge et sexe (EDS) pour les séjours de la population
select distinct
    esm.iep,
    epm.ipp,
    ep.datenais,
    ep.sexe,
    ep.date_deces
from edbm_zpat.EHOP_SEJOUR_MAPPING esm
    inner join EDBM_EDS.EHOP_SEJOUR es
        on es.id_sej = esm.id_sej
    inner join EDBM_EDS.EHOP_PATIENT ep
        on ep.id_pat = es.id_pat
    inner join edbm_zpat.EHOP_PATIENT_MAPPING epm
        on epm.id_pat = ep.id_pat
where esm.iep in (:IEP:)
  and epm.retrait = '0'
