-- @id: cora_ccam_ref
-- Référentiel CCAM : libellé et indicateur classant (CORA_CCAM.CCAM_NV).
-- Attention : CORA_REC.CDAM est l'ancien Catalogue des actes médicaux (codes N032...), pas la CCAM.
select
    code code_acte,
    classant,
    nvl(libelle_long, libelle_court) libelle
from cora_ccam.ccam_nv
