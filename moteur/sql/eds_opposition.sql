-- @id: eds_opposition
-- Patients opposés à la réutilisation de leurs données
select
    ipp,
    date_opposition
from noyau_eds.PATIENTS_OPPOSITION
where ipp in (:IPP:)
