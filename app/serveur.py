"""Suivi DMI : application web locale. Lancer : python app/serveur.py

Écoute uniquement sur le poste (127.0.0.1) : l'application affiche des comptes rendus nominatifs et n'a pas encore
d'authentification. Ne pas l'exposer sur le réseau avant le déploiement serveur (compte CHU, HTTPS).
"""
import os
import re
import sys
import threading
import webbrowser
from pathlib import Path
from urllib.parse import quote

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from fastapi import Body, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from starlette.middleware.trustedhost import TrustedHostMiddleware

import chemins
import donnees
import export
import lancement
import stock

STATIC = Path(os.path.abspath(__file__)).parent / "static"
CSP = ("default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' data:; "
       "connect-src 'self'; frame-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
CSP_DOC = "sandbox; default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src data:; frame-ancestors 'self'"

stock.initialiser()
app = FastAPI(title="Suivi DMI", docs_url=None, redoc_url=None, openapi_url=None)


@app.middleware("http")
async def securite(req: Request, suite):
    # En-tête propre à l'application : une autre page web ouverte sur le poste ne peut pas écrire ici
    if req.method not in ("GET", "HEAD") and req.headers.get("x-suivi") != "1":
        return JSONResponse({"detail": "Requête refusée."}, 403)
    r = await suite(req)
    r.headers.setdefault("Content-Security-Policy", CSP)
    r.headers["X-Content-Type-Options"] = "nosniff"
    r.headers["Referrer-Policy"] = "no-referrer"
    r.headers["Cross-Origin-Resource-Policy"] = "same-origin"
    r.headers["Cache-Control"] = "no-store" if req.url.path.startswith("/api/") else "no-cache"
    return r


# ajouté en dernier : exécuté en premier (refuse un nom d'hôte étranger pointant vers le poste)
app.add_middleware(TrustedHostMiddleware, allowed_hosts=["127.0.0.1", "localhost"])


def audit_ou_404(ident):
    a = stock.audit(ident)
    if not a:
        raise HTTPException(404, "Audit introuvable.")
    return a


def run_ou_404(ident):
    a = audit_ou_404(ident)
    if not donnees.job_valide(a["run"]):
        raise HTTPException(404, "Cet audit n'a pas encore de données.")
    return a


def auteur(req):
    u = req.headers.get("x-utilisateur")
    if u not in {x["id"] for x in stock.utilisateurs()}:
        raise HTTPException(401, "Choisissez votre nom avant de continuer.")
    return u


def config_vide():
    p = chemins.lire_json(chemins.PREREGLAGES / "tyrx.json", {}).get("perimetre", {})
    return {"dispositif": {"nom": "", "codes_lpp": [], "codes_produit": [], "mots_cles": []},
            "entree": {"iep": [], "lpp": True, "cro": True},
            "perimetre": {"date_debut": p.get("date_debut"), "date_fin": p.get("date_fin")},
            "bloc": {"actif": True, "secteurs": [], "references": [], "articles_associes": []},
            "documents": {"mode": "comptage", "type_doc_regex": ".", "categories": []}}


def preparer_config(c):
    if not isinstance(c, dict) or any(k in c and not isinstance(c[k], dict) for k in ("dispositif", "entree", "perimetre", "bloc", "documents")):
        raise HTTPException(422, "Configuration illisible.")
    return {k: v for k, v in c.items() if k not in ("technique", "job_id")}


def prereglages():
    out = [{"id": "vide", "nom": "Autre dispositif", "config": config_vide()}]
    for f in sorted(chemins.PREREGLAGES.glob("*.json")):
        c = chemins.lire_json(f)
        if c:
            out.append({"id": f.stem, "nom": c.get("dispositif", {}).get("nom", f.stem), "config": preparer_config(c)})
    return out


# --- état général
@app.get("/api/etat")
def etat():
    audits = stock.audits()
    for a in audits:
        a["nb"] = len(donnees.poses(a["run"])) if donnees.job_valide(a["run"]) else 0
    return {"utilisateurs": stock.utilisateurs(), "audits": audits, "prereglages": prereglages(), "fictif": chemins.mode_fictif(),
            "catalogue": chemins.lire_json(chemins.MOTEUR / "catalogue.json", []), "lancements": donnees.lancements()}


@app.post("/api/utilisateurs")
def nouvel_utilisateur(d: dict = Body()):
    nom = str(d.get("nom", "")).strip()[:80]
    if not re.search(r"[^\W\d_]", nom):
        raise HTTPException(422, "Indiquez votre nom.")
    return stock.ajouter_utilisateur(nom, str(d.get("role", "")).strip()[:80])


# --- audits
@app.post("/api/audits")
def nouvel_audit(req: Request, d: dict = Body()):
    return stock.creer_audit(str(d.get("nom") or "Nouvel audit")[:120], preparer_config(d.get("config") or config_vide()), d.get("reglages") or {}, auteur(req))


@app.patch("/api/audits/{ident}")
def changer_audit(ident: str, req: Request, d: dict = Body()):
    auteur(req)
    audit_ou_404(ident)
    ch = {k: d[k] for k in ("nom", "config", "reglages", "run", "archive") if k in d}
    if "config" in ch:
        ch["config"] = preparer_config(ch["config"])
    if "reglages" in ch and not isinstance(ch["reglages"], dict):
        raise HTTPException(422, "Réglages illisibles.")
    if "run" in ch and not donnees.job_valide(ch["run"]):
        raise HTTPException(422, "Lancement introuvable.")
    if "archive" in ch:
        ch["archive"] = int(bool(ch["archive"]))
    return stock.modifier_audit(ident, ch)


@app.post("/api/audits/{ident}/lancer")
def lancer(ident: str, req: Request):
    auteur(req)
    try:
        return {"job": lancement.lancer(audit_ou_404(ident))}
    except lancement.Refus as e:
        raise HTTPException(409, str(e))


@app.post("/api/audits/{ident}/arreter")
def arreter(ident: str, req: Request):
    auteur(req)
    try:
        lancement.arreter(audit_ou_404(ident))
    except lancement.Refus as e:
        raise HTTPException(409, str(e))
    return {}


@app.get("/api/audits/{ident}/lancement")
def suivi(ident: str):
    return lancement.etat(audit_ou_404(ident))


# --- données d'un audit
@app.get("/api/audits/{ident}/donnees")
def donnees_audit(ident: str):
    a = run_ou_404(ident)
    j = a["run"]
    return {"run": j, "poses": donnees.poses(j), "categories": donnees.categories(j), "types": donnees.table(j, "types_documents"),
            "meta": chemins.lire_json(chemins.sorties() / j / "meta.json", {}), "version": stock.version(ident), "reponses": stock.reponses(ident)}


@app.get("/api/audits/{ident}/reponses")
def reponses(ident: str, version: int = -1):
    audit_ou_404(ident)
    v = stock.version(ident)
    return {"version": v} if v == version else {"version": v, "reponses": stock.reponses(ident)}


@app.get("/api/audits/{ident}/sejour/{iep}")
def sejour(ident: str, iep: str):
    return donnees.documents(run_ou_404(ident)["run"], iep)


@app.get("/api/audits/{ident}/document/{doc}")
def document(ident: str, doc: str):
    x = donnees.html(run_ou_404(ident)["run"], doc)
    if x is None:
        raise HTTPException(404, "Pas de mise en page d'origine pour ce document.")
    return HTMLResponse(x, headers={"Content-Security-Policy": CSP_DOC})


@app.post("/api/audits/{ident}/recherche")
def recherche(ident: str, d: dict = Body()):   # POST : le terme cherché ne reste pas dans une adresse
    a = run_ou_404(ident)
    return donnees.rechercher(a["run"], str(d.get("terme", ""))[:100], set(a["reglages"].get("masques", [])))


@app.post("/api/audits/{ident}/reponse")
def repondre(ident: str, req: Request, d: dict = Body()):
    qui = auteur(req)
    a = run_ou_404(ident)
    if d.get("pose") not in {p["id"] for p in donnees.poses(a["run"])} or not isinstance(d.get("champ"), str):
        raise HTTPException(422, "Dossier ou élément inconnu.")
    v, ok = d.get("v"), d.get("ok")
    ev = [{"doc": str(e["doc"]), "s": int(e["s"]), "e": int(e["e"]), "txt": str(e["txt"])[:4000], "t": str(e.get("t", "")), "d": str(e.get("d", ""))}
          for e in d.get("ev") or []]
    stock.enregistrer_reponse(ident, d["pose"], d["champ"][:120], None if v is None else str(v)[:20000],
                              ok if ok in {u["id"] for u in stock.utilisateurs()} else None, ev, qui)
    return {"version": stock.version(ident)}


@app.post("/api/audits/{ident}/dossier")
def dossier(ident: str, req: Request, d: dict = Body()):
    qui = auteur(req)
    a = run_ou_404(ident)
    if d.get("pose") not in {p["id"] for p in donnees.poses(a["run"])}:
        raise HTTPException(422, "Dossier inconnu.")
    lu = d.get("lu")
    stock.enregistrer_dossier(ident, d["pose"], str(d.get("com") or "")[:20000], bool(d.get("disc")),
                              lu if lu in {u["id"] for u in stock.utilisateurs()} else None, qui)
    return {"version": stock.version(ident)}


def _telecharger(contenu, nom, mime):
    return Response(contenu, media_type=mime, headers={"Content-Disposition": f"attachment; filename*=UTF-8''{quote(nom)}"})


@app.get("/api/audits/{ident}/tableau.xlsx")
def tableau(ident: str):
    a = run_ou_404(ident)
    return _telecharger(export.classeur(a), f"{a['nom']} - tableau.xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")


@app.get("/api/audits/{ident}/synthese.html")
def synthese(ident: str):
    a = run_ou_404(ident)
    return _telecharger(export.synthese(a), f"{a['nom']} - synthèse.html", "text/html; charset=utf-8")


@app.get("/")
def accueil():
    return FileResponse(STATIC / "index.html")


app.mount("/static", StaticFiles(directory=STATIC), name="static")

if __name__ == "__main__":
    import uvicorn
    port = int(os.environ.get("PORT", "8765"))
    url = f"http://127.0.0.1:{port}"
    print(f"Suivi DMI : {url}\nSorties : {chemins.sorties()}\nCtrl+C pour arrêter.")
    if os.environ.get("SUIVI_DMI_NAVIGATEUR", "1") == "1":
        threading.Timer(1.2, webbrowser.open, [url]).start()
    # pas de journal des accès : les adresses contiennent des IEP
    uvicorn.run(app, host="127.0.0.1", port=port, access_log=False, log_level="warning")
