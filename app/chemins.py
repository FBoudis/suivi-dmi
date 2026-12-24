"""Emplacements : tout vient de l'environnement ou du préréglage du moteur, aucun chemin absolu dans le code."""
import glob
import json
import os
import shutil
from pathlib import Path

# abspath et non resolve() : sous Windows, resolve() remplace un lecteur réseau (U:) par son chemin réseau complet
RACINE = Path(os.path.abspath(__file__)).parent.parent
MOTEUR = RACINE / "moteur"
PREREGLAGES = MOTEUR / "config"


def lire_json(chemin, defaut=None):
    try:
        return json.loads(Path(chemin).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return defaut


def mode_fictif():
    return os.environ.get("SUIVI_DMI_FICTIF") == "1"


def technique():
    """Partie technique de la configuration (connexions, DBConnect2) : fichier du serveur, jamais le navigateur."""
    t = (lire_json(PREREGLAGES / "tyrx.json", {}) or {}).get("technique", {})
    t["dossier_sortie"] = str(sorties())
    return t


def sorties():
    """Dossier des lancements, hors dépôt. SUIVI_DMI_SORTIES, sinon technique.dossier_sortie du préréglage."""
    brut = os.environ.get("SUIVI_DMI_SORTIES")
    if not brut:
        t = (lire_json(PREREGLAGES / "tyrx.json", {}) or {}).get("technique", {})
        brut = t.get("dossier_sortie", "../03_LIVRABLES/moteur")
        if mode_fictif():
            brut += "_fictif"
    p = Path(brut)
    p = Path(os.path.abspath(p if p.is_absolute() else RACINE / p))
    p.mkdir(parents=True, exist_ok=True)
    return p


def rscript():
    """RSCRIPT, sinon le PATH, sinon l'installation Windows la plus récente."""
    r = os.environ.get("RSCRIPT") or shutil.which("Rscript")
    if r:
        return r
    trouves = glob.glob(os.path.join(os.environ.get("ProgramFiles", r"C:\Program Files"), "R", "R-*", "bin", "Rscript.exe"))
    def version(p):
        return [int(x) if x.isdigit() else 0 for x in Path(p).parts[-3].replace("R-", "").split(".")]
    return max(trouves, key=version) if trouves else None
