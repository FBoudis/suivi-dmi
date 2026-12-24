"""Emplacements : tout vient de l'environnement ou du préréglage du moteur, aucun chemin absolu dans le code."""
import glob
import json
import os
import re
import shutil
from pathlib import Path

# abspath et non resolve() : sous Windows, resolve() remplace un lecteur réseau (U:) par son chemin réseau complet
RACINE = Path(os.path.abspath(__file__)).parent.parent
MOTEUR = RACINE / "moteur"
PREREGLAGES = MOTEUR / "config"
_trouve = None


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


def _renviron(nom):
    """Variable écrite dans .Renviron à la racine du dépôt (fichier local, jamais versionné)."""
    try:
        for l in (RACINE / ".Renviron").read_text(encoding="utf-8", errors="replace").splitlines():
            k, _, v = l.partition("=")
            if k.strip() == nom and v.strip():
                return v.strip().strip("\"'")
    except OSError:
        pass


def _r_du_registre():
    """Dossiers d'installation déclarés par R dans le registre Windows."""
    try:
        import winreg
    except ImportError:
        return
    for racine in (winreg.HKEY_CURRENT_USER, winreg.HKEY_LOCAL_MACHINE):
        for cle in (r"SOFTWARE\R-core\R", r"SOFTWARE\R-core\R64", r"SOFTWARE\WOW6432Node\R-core\R"):
            try:
                with winreg.OpenKey(racine, cle) as k:
                    yield winreg.QueryValueEx(k, "InstallPath")[0]
            except OSError:
                pass


def _disques():
    """Disques du poste (pas les lecteurs réseau, trop lents à parcourir)."""
    if os.name != "nt":
        return []
    import ctypes
    import string
    return [f"{d}:\\" for d in string.ascii_uppercase if ctypes.windll.kernel32.GetDriveTypeW(f"{d}:\\") == 3]


def r_installes(bases):
    """Rscript.exe sous R/R-x.y.z ou R-x.y.z, dans chaque base ou dans un de ses dossiers (D:/Programmes/R/R-4.4.1)."""
    return sorted({f for b in bases for m in ("R-*", "R/R-*", "*/R-*", "*/R/R-*") for f in glob.glob(os.path.join(glob.escape(b), *m.split("/"), "bin", "Rscript.exe"))})


def _version(f):
    return [int(x) for x in re.findall(r"\d+", Path(f).parts[-3])]


def rscript():
    """RSCRIPT (environnement ou .Renviron), sinon le PATH, le registre Windows, puis les disques du poste."""
    global _trouve
    for r in (os.environ.get("RSCRIPT"), _renviron("RSCRIPT")):
        if r and shutil.which(r):
            return shutil.which(r)
    if _trouve and os.path.exists(_trouve):
        return _trouve
    _trouve = shutil.which("Rscript")
    if not _trouve and os.name == "nt":
        declares = [f for f in (os.path.join(d, "bin", "Rscript.exe") for d in _r_du_registre()) if os.path.exists(f)]
        _trouve = declares[0] if declares else max(r_installes([*_disques(), os.environ.get("LOCALAPPDATA", "C:\\")]), key=_version, default=None)
    return _trouve
