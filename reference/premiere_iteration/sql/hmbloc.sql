select distinct
    trim(m.mp_cleippcomp) ipp,
    trim(m.mp_clenipcomp) iep,
    b.fsi_id,
    b.fsi_datedebut,
    b.fsi_hdebut,
    b.fsi_secteurlib,
    b.fsi_sallelib,
    b.fsi_statut,
    b.fsi_acte,
    b.fsi_actelib2,
    b.fsi_libelle,
    b.fsi_septicite,
    b.fsi_reprise
from bfsi@hmbloc b
    inner join pmouv@hmbloc m
        on b.mp_id = m.mp_id
where trim(m.mp_clenipcomp) in (:IEP:)