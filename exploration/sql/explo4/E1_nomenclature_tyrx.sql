-- E1. Code(s) LPP de TYRX dans la nomenclature CORA
select code_lpp, lib_lpp, ref_commerciale, facturable, flag_t2a,
       date_debut_t2a, date_fin_t2a, flag_intra_ghs, date_debut_intraghs,
       date_fin_validite, produit_tracable
from cora_ccam.lpp
where regexp_like(lib_lpp || ' ' || ref_commerciale,
                  'tyr ?-?x|R220525|envelop[a-z]* *antibact|antibact[a-z]* *absorb|treillis antibact|CMRM', 'i')
order by code_lpp
