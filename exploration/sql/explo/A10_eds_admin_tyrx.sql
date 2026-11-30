-- A10. TYRX tracé côté pharmacie (administrations / prescriptions) ?
select count(*) nb
from DATA_EDS.ADMIN_MEDICAMENTS
where regexp_like(nom_commercial, 'tyr ?-?x|R220525', 'i')
