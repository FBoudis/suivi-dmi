"""Test de bout en bout, sur données fictives : l'application lance le moteur R puis lit ses sorties.
   python app/tests/test_app.py      (demande R, nanoparquet ou arrow, et httpx)"""
import io
import os
import sys
import tempfile
import time
from pathlib import Path

SORTIES = Path(tempfile.mkdtemp(prefix="suivi_dmi_test_"))
os.environ.update(SUIVI_DMI_SORTIES=str(SORTIES), SUIVI_DMI_FICTIF="1")
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from fastapi.testclient import TestClient
from openpyxl import load_workbook

import chemins
import donnees
import lancement
import serveur

echecs = 0


def verif(cond, msg):
    global echecs
    print("OK   " if cond else "ECHEC", msg)
    echecs += not cond


c = TestClient(serveur.app, base_url="http://127.0.0.1", headers={"X-Suivi": "1"})
verif(TestClient(serveur.app, base_url="http://127.0.0.1").post("/api/utilisateurs", json={"nom": "X"}).status_code == 403, "écriture refusée sans l'en-tête de l'application")
verif(TestClient(serveur.app, base_url="http://pirate.example").get("/api/etat").status_code == 400, "nom d'hôte étranger refusé")
u = c.post("/api/utilisateurs", json={"nom": "Camille Renaud"}).json()
u2 = c.post("/api/utilisateurs", json={"nom": "Chloé Roux"}).json()
verif(u["id"] == "CR" and u2["id"] == "CR2", "initiales uniques")
verif(c.post("/api/audits", json={}).status_code == 401, "création refusée sans utilisateur")
c.headers["X-Utilisateur"] = "CR"

pre = {p["id"]: p for p in c.get("/api/etat").json()["prereglages"]}
verif({"tyrx", "prothese_hanche", "vide"} <= set(pre), "préréglages du moteur proposés")
verif(all("technique" not in p["config"] for p in pre.values()), "connexions jamais envoyées au navigateur")

# la partie technique et les fichiers du serveur ne viennent pas du navigateur
p = lancement.preparer({"technique": {"dbconnect_path": "pirate.r"}, "entree": {"fichier_iep": "/etc/passwd", "iep": []}}, "j")
verif(p["technique"]["dbconnect_path"] != "pirate.r" and "fichier_iep" not in p["entree"] and p["job_id"] == "j", "configuration technique imposée par le serveur")
verif(not donnees.job_valide("..") and not donnees.job_valide("../x") and not donnees.job_valide("_audits.sqlite"), "nom de lancement contrôlé")

# R est retrouvé hors de Program Files, version la plus récente d'abord
disque = SORTIES / "disque"
for v in ("Programmes/R/R-4.3.2", "Programmes/R/R-4.10.0", "R/R-4.4.1"):
    (disque / v / "bin").mkdir(parents=True)
    (disque / v / "bin" / "Rscript.exe").touch()
trouves = chemins.r_installes([str(disque)])
verif(len(trouves) == 3 and "R-4.10.0" in max(trouves, key=chemins._version), "R trouvé dans D:/Programmes/R, dernière version choisie")


def lancer(preset, cols, perso=()):
    cfg = pre[preset]["config"]
    cfg["documents"]["mode"] = "complet"
    a = c.post("/api/audits", json={"nom": preset, "config": cfg, "reglages": {"cols": cols, "perso": list(perso), "kw": {}, "masques": []}}).json()
    r = c.post(f"/api/audits/{a['id']}/lancer")
    assert r.status_code == 200, r.text
    verif(c.post(f"/api/audits/{a['id']}/lancer").status_code == 409, f"{preset} : un seul lancement à la fois")
    for _ in range(240):
        s = c.get(f"/api/audits/{a['id']}/lancement").json()
        if s["statut"] != "en_cours":
            break
        time.sleep(0.25)
    verif(s["statut"] == "termine", f"{preset} : extraction terminée ({s['message']})")
    return a["id"], c.get(f"/api/audits/{a['id']}/donnees").json()


cols = ["SOURCES_POSE", "LOT_BLOC", "LOT_CRO", "CONCORDANCE_LOT_BLOC_CRO", "QTE_LPP", "SEXE"]
t, d = lancer("tyrx", cols)
P = {x["iep"]: x for x in d["poses"]}
verif(len(P) == 4 and P["900001"]["date"] == "2024-03-12" and P["900001"]["v"]["LOT_BLOC"] == "R220525" and P["900001"]["v"]["SOURCES_POSE"] == "Bloc + LPP + CRO", "TYRX : poses lues")
verif(any(k["col"] == "QTE_LPP" for k in P["900004"]["cts"]), "TYRX : alertes rattachées aux colonnes")
docs = c.get(f"/api/audits/{t}/sejour/900001").json()
verif(len(docs) == 3 and {"Comptes rendus opératoires"} < {x["c"] for x in docs}, "tous les documents du séjour")
r = c.get(f"/api/audits/{t}/document/1001")
verif("sandbox" in r.headers["content-security-policy"] and "TYRX" in r.text, "document d'origine isolé")
r = c.post(f"/api/audits/{t}/recherche", json={"terme": "Diabete"}).json()
verif(r["nb"] == 1 and r["passages"][0]["p"][1] == "diabète", "recherche sans accents, texte d'origine rendu")
verif(c.post(f"/api/audits/{t}/recherche", json={"terme": "infection"}).json()["passages"][0]["neg"], "négation signalée")

h, dh = lancer("prothese_hanche", cols + ["CONCORDANCE_POSE_FACTURE"], [{"k": "p1", "l": "Voie d'abord", "o": ["Antérieure", "Postérieure"], "kw": []}, {"k": "p2", "l": "Note", "o": None, "kw": []}])
H = {x["iep"]: x for x in dh["poses"]}
verif(len(H) == 3, "hanche : poses trouvées avec le préréglage livré")
verif(any("H71037" in k["t"] and "H79999" in k["t"] for k in H["910002"]["cts"]), "hanche : alerte de lot avec les deux valeurs")

pid = H["910002"]["id"]
ev = [{"doc": "2002", "s": 0, "e": 5, "txt": "COMPT", "t": "CR", "d": "2025-04-08"}]
rep = lambda **k: c.post(f"/api/audits/{h}/reponse", json={"pose": pid, **k})
verif(rep(champ="LOT_CRO", v="=1+1", ok="CR", ev=ev).status_code == 200, "correction enregistrée")
rep(champ="p1", v="Postérieure", ok="CR")
rep(champ="p2", v="Madame Fictive", ok="CR")
rep(champ="CONCORDANCE_LOT_BLOC_CRO", ok="CR")
c.post(f"/api/audits/{h}/dossier", json={"pose": pid, "com": "À revoir", "disc": False, "lu": "CR"})
verif(c.post(f"/api/audits/{h}/reponse", json={"pose": "inconnue", "champ": "x"}).status_code == 422, "dossier inconnu refusé")
z = c.get(f"/api/audits/{h}/reponses").json()
verif(z["reponses"][pid]["f"]["LOT_CRO"]["ev"][0]["txt"] == "COMPT" and z["reponses"][pid]["lu"] == "CR", "réponses relues")
verif("reponses" not in c.get(f"/api/audits/{h}/reponses?version={z['version']}").json(), "rien à renvoyer si rien n'a changé")
wb = load_workbook(io.BytesIO(c.get(f"/api/audits/{h}/tableau.xlsx").content))
ws = wb["Audit"]
ligne = next(x for x in ws.iter_rows(min_row=2) if x[0].value == "910002")
par = {ws.cell(1, i + 1).value: x for i, x in enumerate(ligne)}
verif(par["Lot lu"].value == "=1+1" and par["Lot lu"].data_type == "s", "tableau : correction exportée, jamais comme formule")
verif("Lot bloc" not in (par["Points à vérifier"].value or "") and par["Relu par"].value == "Camille Renaud", "tableau : point vérifié retiré, relecteur nommé")
verif(wb["Preuves"].max_row == 2 and wb["Historique"].max_row > 5, "tableau : preuves et historique")
syn = c.get(f"/api/audits/{h}/synthese.html").text
verif("Postérieure" in syn and not any(x in syn for x in (*H, "Madame Fictive", "À revoir")), "synthèse sans IEP ni texte libre")

# relance : le travail de l'équipe reste
avant = c.get(f"/api/audits/{h}/reponses").json()["reponses"]
c.post(f"/api/audits/{h}/lancer")
for _ in range(240):
    if c.get(f"/api/audits/{h}/lancement").json()["statut"] != "en_cours":
        break
    time.sleep(0.25)
n = c.get(f"/api/audits/{h}/donnees").json()
verif(n["run"] != dh["run"] and n["reponses"] == avant, "relance : réponses et preuves conservées")
verif(c.patch(f"/api/audits/{h}", json={"run": dh["run"]}).json()["run"] == dh["run"], "retour à un lancement précédent")

# configuration refusée par le moteur : message lisible
a = c.post("/api/audits", json={"nom": "ko", "config": {**pre["tyrx"]["config"], "grille": "inconnue"}}).json()["id"]
c.post(f"/api/audits/{a}/lancer")
for _ in range(120):
    s = c.get(f"/api/audits/{a}/lancement").json()
    if s["statut"] != "en_cours":
        break
    time.sleep(0.25)
verif(s["statut"] == "erreur" and "Grille inconnue" in s["message"], "erreur du moteur affichée")

print("\nTous les tests passent" if not echecs else f"\n{echecs} échec(s)")
sys.exit(bool(echecs))
