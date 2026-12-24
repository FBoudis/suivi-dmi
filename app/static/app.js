// Suivi DMI : interface. Tout texte venant des bases passe par h() ; les documents d'origine s'ouvrent dans un cadre isolé.
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const h = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const ic = {ok: 'M4 9.5l3.2 3.2L14 6', x: 'M5 5l8 8M13 5l-8 8', up: 'M5 11l4-4 4 4', dn: 'M5 7l4 4 4-4', rt: 'M7 5l4 4-4 4', back: 'M8 4L3 9l5 5M3.5 9H15', side: 'M3 4h12v10H3zM7 4v10', warn: 'M9 5v5M9 13v.1', file: 'M5 2.5h5l3.5 3.5v9.5H5zM10 2.5V6h3.5', plus: 'M9 4v10M4 9h10'};
const I = n => `<svg class="i" viewBox="0 0 18 18" aria-hidden="true"><path d="${ic[n]}"/></svg>`;
const fd = d => d ? d.split('-').reverse().join('/') : 'sans date';
const sansAccent = c => c.normalize('NFD')[0].toLowerCase()[0];
const norm = s => String(s).replace(/[^\x00-\x40\x5b-\x7f]/g, sansAccent);   // garde la longueur du texte
const maj = s => s ? s[0].toUpperCase() + s.slice(1) : s;
const plur = (n, m) => `${n} ${m}${n > 1 ? 's' : ''}`;
const memoire = {lire(k) { try { return localStorage.getItem('suivi-dmi-' + k) || '' } catch { return '' } }, ecrire(k, v) { try { localStorage.setItem('suivi-dmi-' + k, v) } catch {} }};

const SRC = ['Croisement', 'HMBloc', 'Compte rendu', 'CORA', 'EDS'];
const SRCD = {HMBloc: 'Traçabilité et interventions du bloc', 'Compte rendu': 'Texte des comptes rendus opératoires', CORA: 'PMSI, actes et facturation', EDS: 'Patient', Croisement: 'Comparaison entre les sources'};
const DEF = ['SOURCES_POSE', 'CONCORDANCE_LOT_BLOC_CRO', 'CONCORDANCE_POSE_FACTURE', 'ACTE_BLOC', 'REFERENCE_BLOC', 'LOT_BLOC', 'ARTICLES_ASSOCIES_BLOC', 'TOUS_ARTICLES_AVEC_LOT_BLOC', 'ACTE_CRO', 'LOT_CRO', 'INDICATION', 'GHM', 'DP_RSS', 'ACTE_CLASSANT_PRINCIPAL', 'QTE_LPP', 'AGE_POSE', 'SEXE'];
const CRO = 'Comptes rendus opératoires';
const COULEURS = ['#ffd9a0', '#a9dcd9', '#f3b8aa', '#c9d8a4', '#c5cdf0', '#e6c4de'];

/* ---------- état ---------- */
let E = {utilisateurs: [], audits: [], prereglages: [], catalogue: [], lancements: []}, U = memoire.lire('utilisateur'), AID = memoire.lire('audit');
let D = null, DOCS = {}, RUN = null, TROUVE = null;
const V = {d: '', k: '', doc: '', hit: 0, f: 'tous', fa: '', s: '', p: 'el', min: false, tri: ['iep', 1], xs: '', xm: 'type', xh: false, xo: {}, set: 'disp', syn: 'res', term: '', surl: '', rep: '', edit: false, det: {}, err: '', errt: '', pc: '', max: 150, liste: [], orig: false, vu: new Set()};
const A = () => E.audits.find(a => a.id == AID), R = () => A().reglages, C = () => A().config, DS = () => D?.poses || [], cur = () => DS().find(d => d.id == V.d);
const CATK = k => E.catalogue.find(c => c.colonne == k);

/* ---------- serveur ---------- */
async function api(methode, url, corps, garder) {
  const r = await fetch('/api/' + url, {method: methode, keepalive: !!garder, headers: {'X-Suivi': '1', 'X-Utilisateur': U, ...(corps ? {'Content-Type': 'application/json'} : {})}, body: corps ? JSON.stringify(corps) : undefined});
  if (!r.ok) throw new Error((await r.json().catch(() => ({}))).detail || 'Le serveur ne répond pas correctement.');
  return r.json();
}
let file = Promise.resolve();   // enregistrements envoyés dans l'ordre
const attente = new Map();
function envoyer(cle, f, delai = 0) {
  clearTimeout(attente.get(cle)?.t);
  const partir = garder => { attente.delete(cle); file = file.then(() => f(garder)).catch(e => toast('Non enregistré. ' + e.message)); return file };
  if (delai) attente.set(cle, {t: setTimeout(partir, delai), partir}); else return partir();
}
const vider = garder => { [...attente.values()].forEach(a => { clearTimeout(a.t); a.partir(garder) }); return file };
addEventListener('pagehide', () => vider(true));

const patch = (ch, delai) => { const id = AID; return envoyer('audit' + id, g => api('PATCH', 'audits/' + id, ch(), g), delai) };
const saveA = (delai = 400) => { const a = A(); return patch(() => ({nom: a.nom, config: a.config, reglages: a.reglages}), delai) };
const ans = id => D.reponses[id] ??= {f: {}, com: '', disc: false, lu: null}, lire = (d, k) => D.reponses[d.id]?.f[k];
function enr(id, k, x, delai) { const aud = AID; ans(id).f[k] = x; return envoyer(`r${id}|${k}`, g => api('POST', `audits/${aud}/reponse`, {pose: id, champ: k, v: x.v ?? null, ok: x.ok ?? null, ev: x.ev || []}, g), delai) }
function enrD(id, delai) { const aud = AID, a = ans(id); return envoyer('d' + id, g => api('POST', `audits/${aud}/dossier`, {pose: id, com: a.com, disc: a.disc, lu: a.lu}, g), delai) }
const copie = (d, k) => structuredClone(lire(d, k) || {ev: []});
const retourR = (d, k) => { const x = copie(d, k), id = d.id; return () => enr(id, k, x) };

async function charger() {
  D = null; DOCS = {}; TROUVE = null; V.erreur = ''; const a = A(); if (!a?.run) return;
  V.charge = true; draw();
  try { const r = await api('GET', `audits/${a.id}/donnees`); if (AID != a.id) return; D = r; a.nb = r.poses.length } catch (e) { V.erreur = e.message }
  V.charge = false; draw();
}
async function chargerDocs(d) {
  if (DOCS[d.iep]) return;
  const id = AID;
  try { const x = await api('GET', `audits/${id}/sejour/${encodeURIComponent(d.iep)}`); if (id != AID) return; DOCS[d.iep] = x } catch (e) { DOCS[d.iep] = []; toast(e.message) }
}
const actualiser = async () => { const e = await api('GET', 'etat'); E = e };

/* ---------- lecture des données ---------- */
const usr = id => E.utilisateurs.find(u => u.id == id) || {id: id || '?', nom: id || ''};
const av = id => `<span class="av" style="background:${COULEURS[Math.max(0, E.utilisateurs.findIndex(u => u.id == id)) % COULEURS.length]}" title="${h(usr(id).nom)}">${h(usr(id).id)}</span>`;
let mem = {al: new Map()};   // calculs valables pour un seul affichage
const consts = d => {
  let m = mem.al.get(d.id); if (m) return m; m = new Map();
  for (const c of d.cts) { const k = c.col && R().cols.includes(c.col) ? c.col : 'ctl:' + c.ctl, x = m.get(k); if (x) x.t += ' ' + c.t; else m.set(k, {t: c.t, l: c.col ? CATK(c.col)?.libelle : c.l}) }
  mem.al.set(d.id, m); return m };
const val = (d, k) => k.startsWith('ctl:') ? consts(d).get(k)?.t || '' : lire(d, k)?.v ?? d.v[k] ?? '';
const alerte = (d, k) => { const c = consts(d).get(k); return c && !lire(d, k)?.ok ? c.t : '' };
const vide = k => (mem.vide ??= {})[k] ??= DS().length > 0 && DS().every(d => !val(d, k) && !consts(d).has(k)) ? 1 : 0;
const F = tout => mem['F' + !!tout] ??= [...E.catalogue.filter(c => R().cols.includes(c.colonne) && (tout || !vide(c.colonne))).map(c => ({k: c.colonne, l: c.libelle, s: c.source})).sort((a, b) => SRC.indexOf(a.s) - SRC.indexOf(b.s)), ...R().perso.map(p => ({...p, s: 'Mes colonnes', perso: true}))];
const constats = d => [...consts(d)].filter(([k]) => k.startsWith('ctl:')).map(([k, c]) => ({k, l: c.l, s: 'Autres constats', ctl: true}));
const als = d => (consts(d).size ? [...F().filter(f => alerte(d, f.k)), ...constats(d).filter(f => alerte(d, f.k))] : []);
const champ = (k, d = cur()) => F(1).find(f => f.k == k) || (d && constats(d).find(f => f.k == k));
const stat = d => { const a = D.reponses[d.id]; return a?.lu ? ['clos', 'Relu'] : a?.disc ? ['disc', 'À discuter'] : ['faire', 'À relire'] };
const taux = k => DS().length ? Math.round(DS().filter(d => val(d, k)).length / DS().length * 100) : null;
const docs = d => (DOCS[d.iep] || []).filter(x => !R().masques.includes(x.c));

/* ---------- mots-clés ---------- */
function motsDefaut(k) {
  const x = C().dispositif || {}, mots = [...(x.mots_cles || []), ...(x.codes_produit || [])];
  if (/LOT/.test(k)) return ['lot'];
  if (k == 'ACTE_CRO' || k == 'ACTE_BLOC' || k.startsWith('ACTE_CLASS')) return ['intervention', 'acte'];
  return {TYPE_INTERVENTION_CRO: ['changement', 'reprise', 'implantation', 'remplacement'], INDICATION: ['indication', 'motif'], ANTIBIOTIQUES_CRO: ['antibioprophylaxie', ...(C().antibiotiques || [])], TEMPS_SCOPIE: ['scopie'], SEPTICITE_BLOC: ['infect', 'septique'], DP_RSS: [], DR_RSS: [], GHM: [], SEXE: [], AGE_POSE: [], UF_POSE: [], DUREE_SEJOUR: [], IMC_BLOC: ['imc', 'poids'], DUREE_BLOC_MIN: ['durée']}[k] || mots;
}
const motsDe = k => { const p = R().perso.find(x => x.k == k); return p ? p.kw : R().kw[k] || motsDefaut(k) };
// valeurs du dossier à retrouver dans les documents (les lots, par exemple)
const valeursDe = (d, k) => /LOT/.test(k) && k != 'TOUS_ARTICLES_AVEC_LOT_BLOC' ? ['LOT_BLOC', 'LOT_CRO'].flatMap(c => (d.v[c] || '').split(/,\s*/)).filter(x => x.length > 3) : [];
const kws = k => V.surl ? [V.surl] : [...motsDe(k), ...(cur() ? valeursDe(cur(), k) : [])];
function hits(txt, ks) {
  const t = norm(txt), o = [];
  for (const k of new Set(ks)) { const n = norm(k.trim()).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); if (!n) continue; for (const m of t.matchAll(new RegExp(`(?<![a-z0-9])${n}${n.length < 4 ? '(?![a-z0-9])' : '[a-z]*'}`, 'g'))) o.push([m.index, m.index + m[0].length]) }
  let fin = -1; return o.sort((a, b) => a[0] - b[0] || b[1] - a[1]).filter(x => x[0] >= fin && (fin = x[1], true));
}
const cptH = (x, ks) => { const c = (mem.h ??= new Map()), k = x.id + '|' + ks.join('|'); if (!c.has(k)) c.set(k, hits(x.x, ks)); return c.get(k) };
const neg = (txt, s) => /\b(pas d|aucun|sans|ni d|absence)/.test(norm(txt.slice(Math.max(0, s - 300), s)).split(/[.\n]/).pop());

/* ---------- petits composants ---------- */
let tt; function toast(m, undo) { const t = $('#toast'); t.innerHTML = `<span>${h(m)}</span>${undo ? '<button>Annuler</button>' : ''}`; t.hidden = false; if (undo) t.querySelector('button').onclick = () => { undo(); t.hidden = true; draw() }; clearTimeout(tt); tt = setTimeout(() => t.hidden = true, 6000) }
let retour; function pop(html, r, from) { const p = $('#pop'); p.innerHTML = html; p.hidden = false; p.scrollTop = 0; const w = p.offsetWidth, H = p.offsetHeight; p.style.left = Math.max(8, Math.min(r.left, innerWidth - w - 8)) + 'px'; p.style.top = (r.bottom + H + 12 < innerHeight ? r.bottom + 8 : Math.max(8, r.top - H - 8)) + 'px'; retour = from }
const fermer = () => { $('#pop').hidden = true; retour?.focus?.(); retour = null };
const LISTES = {lpp: ['dispositif', 'codes_lpp'], refs: ['dispositif', 'codes_produit'], mots: ['dispositif', 'mots_cles'], sect: ['bloc', 'secteurs']};
const puces = id => id.startsWith('k-') ? motsDe(id.slice(2)) : [].concat(C()[LISTES[id][0]]?.[LISTES[id][1]] || []);
function puces_(id, l) { if (id.startsWith('k-')) { const k = id.slice(2), p = R().perso.find(x => x.k == k); if (p) p.kw = l; else R().kw[k] = l } else (C()[LISTES[id][0]] ??= {})[LISTES[id][1]] = l; saveA() }
const chips = id => `<div class="chips">${puces(id).map((k, i) => `<span class="chip">${h(k)}<button data-a="chipx" data-id="${h(id)}" data-i="${i}" aria-label="Retirer ${h(k)}">${I('x')}</button></span>`).join('')}<input id="chip-${h(id)}" data-chip="${h(id)}" placeholder="Ajouter" aria-label="Ajouter un terme"></div>`;
const colBox = pf => SRC.map(s => `<div class="cg"><h3>${s}</h3><p class="hint">${SRCD[s]}</p>${E.catalogue.filter(c => c.source == s).map(c => { const t = taux(c.colonne); return `<label class="chk"><input type="checkbox" id="${pf}${c.colonne}" data-col="${c.colonne}" ${R().cols.includes(c.colonne) ? 'checked' : ''}><span>${h(c.libelle)}</span>${t == null ? '' : `<em class="num ${t ? '' : 'nul'}">${t ? t + ' %' : 'Vide'}</em>`}</label>` }).join('')}</div>`).join('');
const seg = (a, l, v, st = '') => `<div class="seg" style="${st}">${l.map(([i, t]) => `<button data-a="${a}" data-id="${i}" aria-pressed="${v == i}">${t}</button>`).join('')}</div>`;

/* ---------- écrans ---------- */
const ETAPES = [['disp', 'Dispositif', 'Quel dispositif suivez-vous ?'], ['info', 'Informations', 'Quels documents voulez-vous lire ?'], ['lance', 'Extraction', 'Lancer l\'extraction']];
// ce qui manque pour quitter la première étape : [champ, message]
function manque() {
  const c = C(), x = c.dispositif || {}, p = c.perimetre || {}, n = k => [].concat(x[k] || []).length;
  if (!x.nom) return ['dn', R().pre ? 'Indiquez le nom du dispositif.' : 'Choisissez d\'abord un dispositif.'];
  if (!p.date_debut || !p.date_fin || p.date_debut > p.date_fin) return ['d1', 'La date de début doit précéder la date de fin.'];
  if (!n('codes_lpp') && !n('codes_produit') && !n('mots_cles') && ![].concat(c.entree?.iep || []).length) return ['mots', 'Ajoutez au moins un code LPP ou un nom à chercher.'];
}
function bloquer() { const m = manque(); V.err = m?.[0] || ''; V.errt = m?.[1] || ''; if (!m) return false; V.set = 'disp'; if (m[0] == 'mots' && (R().pre || '') != 'vide') V.det.ident = true; draw(); toast(m[1]); (document.getElementById(m[0] == 'mots' ? 'chip-mots' : m[0]) || $('.cartes button'))?.focus(); return true }
function persos() {
  const P = R().perso, p = P.find(x => x.k == V.pc) || P[0];
  return `<p class="mut sm" style="margin-bottom:12px">Pour noter ce que les bases ne donnent pas. Vous pourrez aussi en ajouter plus tard, depuis le tableau.</p>${P.length ? `<div class="gq"><div class="gl">${P.map(x => `<button data-a="pc" data-id="${x.k}" ${x == p ? 'aria-current="true"' : ''}>${h(x.l)}</button>`).join('')}</div><div class="ge"><div><label class="l" for="ql">Nom de la colonne</label><input id="ql" value="${h(p.l)}"></div><div><label class="l" for="qo">Réponses possibles</label><textarea id="qo" rows="3">${h((p.o || []).join('\n'))}</textarea><p class="hint">Une par ligne. Vide : réponse en texte libre.</p></div><div><span class="l">Mots-clés à repérer dans les documents</span>${chips('k-' + p.k)}</div><div><button class="lnk" data-a="delp">Supprimer cette colonne</button></div></div></div>` : ''}<button class="btn" style="margin-top:12px" data-a="addp">${I('plus')} Ajouter une colonne</button>`;
}
const attendre = () => `<div class="wrap"><div class="panel">${V.erreur ? `<h2>Données indisponibles</h2><p class="err">${h(V.erreur)}</p><a class="btn" href="#reglages">Ouvrir le paramétrage</a>` : V.charge ? '<h2>Ouverture des données</h2><p class="mut" style="margin-top:8px">La première ouverture prépare les documents, cela peut prendre un moment.</p>' : '<h2>Aucun dossier pour le moment</h2><p class="mut" style="margin:8px 0 16px">Définissez le dispositif et les éléments à récupérer, puis lancez l\'extraction.</p><a class="btn pri" href="#reglages">Ouvrir le paramétrage</a>'}</div></div>`;

const views = {
qui() { return `<div class="wrap seul"><h1>Qui êtes-vous ?</h1><p class="mut" style="margin-top:8px">Votre nom accompagne vos réponses, pour que l'équipe sache qui a relu quoi.</p>
<div class="panel">${E.utilisateurs.map(u => `<button class="btn" style="justify-content:flex-start;min-height:52px" data-a="user" data-id="${h(u.id)}">${av(u.id)}<span>${h(u.nom)}${u.role ? `<br><span class="sm mut">${h(u.role)}</span>` : ''}</span></button>`).join('')}
<form id="fqui" style="display:grid;gap:12px"><div><label class="l" for="qn">${E.utilisateurs.length ? 'Ajouter une personne' : 'Votre nom'}</label><input id="qn" autocomplete="name" required placeholder="Prénom Nom"></div><div><label class="l" for="qr">Fonction <span class="mut" style="font-weight:400">(facultatif)</span></label><input id="qr" autocomplete="organization-title"></div><div><button class="btn pri">Commencer</button></div></form></div></div>` },

audits() { return `<div class="wrap"><div class="top"><div><h1>Audits</h1><p class="mut" style="margin-top:6px">Un audit suit un dispositif sur une période. L'équipe partage les mêmes dossiers.</p></div><button class="btn pri" data-a="new">Nouvel audit</button></div>
<div>${E.audits.map(a => { const p = a.config.perimetre || {}; return `<button class="audit" data-a="open" data-id="${a.id}"><span><h2>${h(a.nom)}</h2><span class="mut">${h(a.config.dispositif?.nom || 'Dispositif à définir')}, du ${fd(p.date_debut)} au ${fd(p.date_fin)}</span></span><span><span class="prog"><i style="width:${a.nb ? Math.min(100, a.relus / a.nb * 100) : 0}%"></i></span><span class="sm mut num">${a.encours ? 'Extraction en cours' : a.nb ? `${plur(a.relus, 'dossier')} relu${a.relus > 1 ? 's' : ''} sur ${a.nb}` : 'Pas encore lancé'}</span></span><span class="team">${a.equipe.slice(0, 5).map(av).join('')}</span><span class="lnk">Ouvrir</span></button>` }).join('') || '<div class="panel"><h2>Aucun audit</h2><p class="mut" style="margin-top:8px">Créez-en un : choisissez un réglage existant, puis lancez une extraction ou reprenez un lancement déjà fait.</p></div>'}</div></div>` },

reglages() {
  const a = A(), c = C(), x = c.dispositif || {}, per = c.perimetre || {}, n = ETAPES.findIndex(e => e[0] == V.set), cats = [].concat(c.bloc?.articles_associes || []), mode = c.documents?.mode || 'aucun', P = R().perso;
  const choisi = R().pre || E.prereglages.find(p => x.nom && p.config.dispositif.nom == x.nom)?.id || (x.nom ? 'vide' : '');
  const det = (id, t, info, corps) => `<details class="det" data-det="${id}" ${V.det[id] ? 'open' : ''}><summary>${I('rt')}<span><b>${t}</b><small>${h(info)}</small></span></summary><div class="detc">${corps}</div></details>`;
  const err = k => V.err == k ? `<p class="err1" id="err-${k}">${h(V.errt)}</p>` : '', inv = k => V.err == k ? `aria-invalid="true" aria-describedby="err-${k}"` : '';
  const codes = [...[].concat(x.codes_lpp || []).map(k => 'LPP ' + k), ...[].concat(x.codes_produit || []), ...[].concat(x.mots_cles || [])];
  const parts = {
  disp: () => `<div class="panel"><fieldset class="fs"><legend class="vh">Dispositif</legend><div class="cartes">${[...E.prereglages].sort((p, q) => (p.id == 'vide') - (q.id == 'vide')).map(p => `<button data-a="pre" data-id="${h(p.id)}" aria-pressed="${choisi == p.id}"><b>${h(p.nom)}</b><small>${p.id == 'vide' ? 'À décrire vous-même' : [].concat(p.config.dispositif.codes_lpp || []).length ? 'Réglage déjà prêt' : 'Codes LPP à compléter'}</small></button>`).join('')}</div></fieldset>
${choisi ? `<div class="f">${choisi == 'vide' ? `<div class="w"><label class="l" for="dn">Nom du dispositif</label><input id="dn" value="${h(x.nom)}" required ${inv('dn')}>${err('dn')}</div>` : ''}
<div><label class="l" for="d1">Posé à partir du</label><input id="d1" type="date" value="${h(per.date_debut)}" required ${inv('d1')}>${err('d1')}</div><div><label class="l" for="d2">Jusqu'au</label><input id="d2" type="date" value="${h(per.date_fin)}" required></div>
${choisi == 'vide' ? `<div class="w"><span class="l">Codes LPP</span>${chips('lpp')}</div><div class="w"><span class="l">Noms du dispositif dans les comptes rendus et au bloc</span>${chips('mots')}<p class="hint">Marque, modèle, abréviation. Un code ou un nom suffit pour commencer.</p>${err('mots')}</div>` : ''}
<div class="w"><label class="l" for="an">Nom de l'audit</label><input id="an" value="${h(a.nom)}"></div></div>
${det('ident', 'Réglages avancés de la recherche', codes.length ? 'Cherche : ' + codes.join(', ') : 'Codes, références, sources, articles associés', `<div class="f">${choisi == 'vide' ? '' : `<div class="w"><span class="l">Codes LPP</span>${chips('lpp')}</div><div class="w"><span class="l">Noms cherchés dans les comptes rendus et au bloc</span>${chips('mots')}</div>`}<div class="w"><span class="l">Références du produit</span>${chips('refs')}</div>
<fieldset class="w fs"><legend class="l">Où chercher les poses</legend>${[['bloc', 'Traçabilité du bloc (HMBloc)', c.bloc?.actif], ['lpp', 'Facturation LPP (CORA)', c.entree?.lpp !== false], ['cro', 'Comptes rendus (EDS)', c.entree?.cro !== false]].map(([i, l, v]) => `<label class="chk"><input type="checkbox" id="pe-${i}" data-porte="${i}" ${v ? 'checked' : ''}>${l}</label>`).join('')}</fieldset>
<div class="w"><span class="l">Articles posés en même temps, à reconnaître</span><p class="hint" style="margin:0 0 8px">Une catégorie et les mots de son libellé, séparés par une barre : tige|queue.</p>${cats.map((y, i) => `<div class="catr"><input id="cn${i}" data-cat="${i}" data-j="categorie" value="${h(y.categorie)}" placeholder="Catégorie" aria-label="Catégorie"><input id="cm${i}" data-cat="${i}" data-j="regex" value="${h(y.regex)}" placeholder="Mots du libellé" aria-label="Mots du libellé"><button class="btn" data-a="catx" data-i="${i}" aria-label="Retirer">${I('x')}</button></div>`).join('')}<button class="lnk" data-a="cat">Ajouter une catégorie</button></div>
<div class="w"><label class="l" for="iep">Ajouter des séjours par IEP</label><textarea id="iep" rows="2">${h([].concat(c.entree?.iep || []).join('\n'))}</textarea><p class="hint">Vous pouvez coller une colonne Excel.</p></div></div>`)}` : ''}</div>`,
  info: () => `<div class="panel"><fieldset class="fs"><legend class="vh">Documents</legend><div class="cartes">${[['complet', 'Tous les documents du séjour', 'Courriers, consultations… Extraction plus longue'], ['comptage', 'Comptes rendus opératoires', 'Plus rapide. Les autres documents sont seulement comptés']].map(([i, l, s]) => `<button data-a="dmode" data-id="${i}" aria-pressed="${(mode == 'complet') == (i == 'complet')}"><b>${l}</b><small>${s}</small></button>`).join('')}</div></fieldset>
${D?.categories.length > 1 ? det('types', 'Types de documents affichés', `${D.categories.filter(y => !R().masques.includes(y.c)).length} sur ${D.categories.length}`, D.categories.map((y, i) => `<label class="chk dty"><input type="checkbox" id="ty${i}" data-type="${h(y.c)}" ${R().masques.includes(y.c) ? '' : 'checked'}><span>${h(y.c)}</span><em class="num">${plur(y.n, 'document')}</em></label>`).join('')) : ''}
${det('elem', 'Colonnes du tableau', `${plur(R().cols.length, 'élément')} déjà choisi${R().cols.length > 1 ? 's' : ''}, modifiable à tout moment`, `<div class="cat">${colBox('c-')}</div>`)}
${det('perso', 'Colonnes à remplir par l\'équipe', P.length ? P.map(p => p.l).join(', ') : 'Aucune pour le moment', persos())}</div>`,
  lance: () => { const s = RUN?.statut, enc = !!a.encours && (!s || s == 'en_cours'), pb = s == 'erreur' || s == 'vide'; return `<div class="panel"><h2>${enc ? 'Extraction en cours' : pb ? s == 'vide' ? 'Aucune pose trouvée' : 'L\'extraction a échoué' : a.run ? 'Données disponibles' : 'Tout est prêt'}</h2>
${enc ? `<div class="prog" style="margin-top:16px" role="progressbar" aria-label="Avancement" aria-valuenow="${RUN?.progression || 0}" aria-valuemin="0" aria-valuemax="100"><i style="width:${RUN?.progression || 2}%"></i></div><p style="margin-top:8px"><b>${h(RUN?.etape || 'Démarrage')}</b> <span class="mut">${h(RUN?.message || '')}</span></p>` : `<div class="recap"><span>Dispositif</span><b>${h(x.nom || 'À définir')}</b><button class="lnk" data-a="set" data-id="disp">Modifier</button><span>Période</span><b>${fd(per.date_debut)} au ${fd(per.date_fin)}</b><button class="lnk" data-a="set" data-id="disp">Modifier</button><span>Documents</span><b>${mode == 'complet' ? 'Tous les documents du séjour' : 'Comptes rendus opératoires'}</b><button class="lnk" data-a="set" data-id="info">Modifier</button></div>`}${pb ? `<p class="err">${h(RUN.message)}</p>` : ''}
${RUN?.journal?.length && (enc || pb) ? det('log', 'Détail technique', 'Journal du moteur', `<div class="log" data-keep="log">${h(RUN.journal.join('\n'))}</div>`) : ''}
${a.run && !enc ? '<p class="mut sm" style="margin-top:14px">Relancer met à jour les données. Vos corrections, colonnes et preuves sont gardées.</p>' : ''}</div>` }};
  const enc = !!a.encours && (!RUN?.statut || RUN.statut == 'en_cours');
  const fin = enc ? '<button class="btn" data-a="stop">Arrêter</button>' : a.run ? `<button class="btn" data-a="run">Relancer l'extraction</button><a class="btn pri" href="#dossiers">Voir ${DS().length > 1 ? `les ${DS().length} dossiers` : 'les dossiers'}</a>` : `<button class="btn pri" data-a="run">Lancer l'extraction</button>`;
  const L = E.lancements, expert = () => `${L.length && !enc ? `<div class="panel" style="margin-top:16px">${det('runs', 'Reprendre une extraction déjà faite', `${plur(L.length, 'extraction')} sur ce poste`, L.slice(0, 20).map(y => `<div class="run"><span><b>${h(y.dispositif || y.job)}</b>, ${plur(y.poses ?? 0, 'pose')}<br><span class="sm mut">${y.periode ? `du ${fd(y.periode.debut)} au ${fd(y.periode.fin)}, ` : ''}fait le ${h(y.genere_le ? fd(y.genere_le.slice(0, 10)) + y.genere_le.slice(10, 16) : '?')}</span></span>${y.job == a.run ? '<span class="mut">Affichée</span>' : `<button class="btn" data-a="prendre" data-id="${h(y.job)}">Afficher</button>`}</div>`).join(''))}</div>` : ''}<div class="expert">${det('avance', 'Configuration complète', 'Pour les réglages fins du moteur (JSON)', `<p class="mut sm" style="margin-bottom:10px">Les clés sont décrites dans moteur/README.md.</p><textarea id="json" class="code" rows="20" spellcheck="false" aria-label="Configuration JSON">${h(JSON.stringify(c, null, 2))}</textarea><button class="btn" style="margin-top:10px" data-a="json">Appliquer</button>`)}<button class="lnk" data-a="archiver">Retirer cet audit de la liste</button></div>`;
  return `<div class="wrap etr"><ol class="etapes">${ETAPES.map(([i, l], k) => `<li class="${k < n ? 'fait' : ''}"><button data-a="set" data-id="${i}" ${k == n ? 'aria-current="step"' : ''}><i>${k < n ? I('ok') : k + 1}</i>${l}</button></li>`).join('')}</ol>
<h1 tabindex="-1" id="etape">${ETAPES[n][2]}</h1>${parts[V.set]()}
<div class="pied">${n ? `<button class="btn" data-a="set" data-id="${ETAPES[n - 1][0]}">Précédent</button>` : ''}<span class="sp"></span>${n < 2 ? `<button class="btn pri" data-a="set" data-id="${ETAPES[n + 1][0]}">Suivant</button>` : fin}</div>${n == 2 ? expert() : ''}</div>` },

dossiers() {
  const X = DS(); if (!X.length) return attendre();
  const cols = F(), cache = E.catalogue.filter(c => R().cols.includes(c.colonne) && vide(c.colonne)), L = liste(), gs = [];
  cols.forEach(c => { const l = gs.at(-1); l && l[0] == c.s ? l[1]++ : gs.push([c.s, 1]) }); let pg = '';
  const th = (k, l, c = '') => `<th scope="col" class="${c}" aria-sort="${V.tri[0] == k ? V.tri[1] > 0 ? 'ascending' : 'descending' : 'none'}"><button data-a="tri" data-id="${h(k)}">${h(l)}${V.tri[0] == k ? I(V.tri[1] > 0 ? 'up' : 'dn') : ''}</button></th>`;
  const nb = {tous: X.length, faire: 0, disc: 0, clos: 0, al: 0}; X.forEach(d => { nb[stat(d)[0]]++; if (als(d).length) nb.al++ });
  return `<div class="tv"><div class="tb"><input id="ls" type="search" placeholder="IEP, lot, acte, diagnostic…" value="${h(V.s)}" aria-label="Chercher dans le tableau">${seg('fil', [['tous', 'Tous'], ['faire', 'À relire'], ['disc', 'À discuter'], ['clos', 'Relus'], ['al', 'Avec alerte']].map(([i, l]) => [i, `${l} <span class="num mut">${nb[i]}</span>`]), V.f)}${V.fa ? `<span class="chip">${h(V.fal)}<button data-a="fax" aria-label="Retirer ce filtre">${I('x')}</button></span>` : ''}<span class="sp"></span><button class="btn" data-a="cols">Choisir les colonnes</button><button class="btn" data-a="addp">${I('plus')} Ma colonne</button><a class="btn" data-dl href="/api/audits/${AID}/tableau.xlsx">Télécharger</a></div>
<div class="tw" data-keep="tw" id="tw" tabindex="0" role="region" aria-label="Tableau des poses"><table class="gt"><thead><tr class="g"><td class="c0"></td><td></td><td></td>${gs.map(([g, n]) => `<td colspan="${n}" class="fst"><span>${h(g)}</span></td>`).join('')}</tr><tr>${th('iep', 'Dossier', 'c0')}${th('date', 'Pose')}${th('st', 'Statut')}${cols.map(c => { c.f = c.s != pg ? 'fst' : ''; pg = c.s; return th(c.k, c.l, c.f) }).join('')}</tr></thead>
<tbody>${L.slice(0, V.max).map(d => { const [c, l] = stat(d); return `<tr class="${V.d == d.id ? 'vu' : ''}" data-a="dos" data-id="${h(d.id)}"><td class="c0"><button class="num" data-a="dos" data-id="${h(d.id)}">${h(d.iep)}</button></td><td class="num">${fd(d.date)}</td><td><span class="st ${c}">${l}</span></td>${cols.map(k => { const v = val(d, k.k), al = alerte(d, k.k), r = lire(d, k.k), co = r?.v != null && !k.perso; return `<td class="${al ? 'al' : v ? co || k.perso ? 'ok' : '' : 'pr'} ${k.f}" data-a="dos" data-id="${h(d.id)}" data-q="${h(k.k)}" title="${h([v, al, co && 'Corrigé par ' + usr(r.ok).nom].filter(Boolean).join('. '))}">${al ? I('warn') : ''}<span>${h(v || (k.perso ? 'À remplir' : 'Absent'))}</span></td>` }).join('')}</tr>` }).join('')}</tbody></table>${L.length ? L.length > V.max ? `<p class="plus"><button class="btn" data-a="suite">Afficher la suite (${L.length - V.max})</button></p>` : '' : '<p class="mut" style="padding:28px">Aucun dossier ne correspond.</p>'}</div>
<div class="tl"><span class="num">${plur(L.length, 'dossier')}</span><span class="lal">${I('warn')} À vérifier</span><span><b>Corrigé ou rempli par l'équipe</b></span>${cache.length ? `<span class="mut">${cache.length > 1 ? 'Colonnes vides masquées' : 'Colonne vide masquée'} : ${h(cache.map(c => c.libelle).join(', '))}</span>` : ''}</div></div>` },

dossier() {
  const d = cur(); if (!d) return attendre();
  const a = ans(d.id), L = V.liste, i = L.indexOf(d.id), al = als(d), fs = [...F().filter(f => !f.perso), ...constats(d), ...F().filter(f => f.perso)], qui = [d.v.SEXE, d.v.AGE_POSE && d.v.AGE_POSE + ' ans', d.date ? 'pose du ' + fd(d.date) : 'sans date de pose'].filter(Boolean).join(', ');
  return `<div class="dbar"><a class="btn" href="#dossiers">${I('back')} Tous les dossiers</a><h2 class="num">${h(d.iep)} <span>${h(qui)}</span></h2><span class="sp"></span><button class="btn ${a.disc ? 'on' : ''}" data-a="disc" aria-pressed="${a.disc}">À discuter</button><span class="nx"><button class="btn" data-a="voisin" data-i="-1" ${i > 0 ? '' : 'disabled'} aria-label="Dossier précédent">${I('up')}</button><button class="btn" data-a="voisin" data-i="1" ${i < L.length - 1 ? '' : 'disabled'} aria-label="Dossier suivant">${I('dn')}</button></span></div>
<div id="pane">${seg('pane', [['el', 'Éléments'], ['ex', 'Documents'], ['doc', 'Lecture']], V.p, 'flex:1')}</div>
<div class="desk ${V.min ? 'min' : ''}" data-p="${V.p}"><section class="grid" aria-label="Éléments du dossier"><div class="gh ghl"><b>Éléments récupérés</b>${al.length ? `<button class="alb" data-a="q" data-id="${h(al[(al.findIndex(f => f.k == V.k) + 1) % al.length].k)}">${I('warn')} ${plur(al.length, 'point')} à vérifier</button>` : '<span class="mut">Rien à vérifier</span>'}</div>
<div class="qs" data-keep="qs">${[...new Set(fs.map(f => f.s))].map(s => `<div class="sec"><h3>${s}</h3></div>${fs.filter(f => f.s == s).map(f => elem(d, f)).join('')}`).join('')}<div style="padding:12px 16px"><button class="lnk" data-a="addp">Ajouter une colonne</button></div><div style="padding:6px 16px 16px"><label class="l" for="com">Commentaire</label><textarea id="com" rows="2" placeholder="Visible par toute l'équipe">${h(a.com)}</textarea></div></div>
<div class="gf">${a.lu ? `<span class="mut" style="flex:1;align-self:center">Relu par ${h(usr(a.lu).nom)}</span><button class="btn" data-a="reopen">Rouvrir</button>` : `<button class="btn pri" data-a="clos">Marquer comme relu, suivant</button>`}</div></section>
<section class="exp" aria-label="Explorateur de documents">${explo(d)}</section><section class="doc" aria-label="Document">${lecture(d)}</section></div>` },

synthese() {
  const X = DS(), n = X.length; if (!n) return attendre();
  const cols = F(1).filter(f => !f.perso), src = [...new Set(X.flatMap(d => (d.v.SOURCES_POSE || '').split(' + ').filter(Boolean)))], tri = X.filter(d => (d.v.SOURCES_POSE || '').split(' + ').filter(Boolean).length == src.length).length, relus = X.filter(d => stat(d)[0] == 'clos').length;
  const pts = new Map(); let nal = 0; X.forEach(d => als(d).forEach(f => { nal++; const p = pts.get(f.k) || {l: f.l, n: 0}; p.n++; pts.set(f.k, p) }));
  const bar = (l, k, t, x) => `<div class="cr"><div class="t"><span>${h(l)}</span><b class="num">${x ?? k}</b></div><div class="stk"><i class="ok" style="width:${k / t * 100}%"></i></div></div>`;
  const cnt = k => { const m = {}; X.forEach(d => { let v = val(d, k) || (R().perso.some(p => p.k == k) ? 'À remplir' : 'Absent'); if (k == 'AGE_POSE' && +v) v = `${Math.floor(v / 10) * 10} à ${Math.floor(v / 10) * 10 + 9} ans`; m[v] = (m[v] || 0) + 1 }); return Object.entries(m).sort((a, b) => k == 'AGE_POSE' ? a[0].localeCompare(b[0], 'fr', {numeric: true}) : b[1] - a[1]) };
  const opt = F().filter(f => !['LOT_BLOC', 'LOT_CRO', 'IMC_BLOC', 'DUREE_BLOC_MIN'].includes(f.k)), rep = opt.find(f => f.k == V.rep) || opt.find(f => f.k == 'ACTE_BLOC') || opt[0], R10 = rep ? cnt(rep.k) : [];
  const parts = {res: () => `<div class="two"><div class="panel"><h2>Points à vérifier</h2>${[...pts].sort((a, b) => b[1].n - a[1].n).map(([k, p]) => `<button class="li" data-a="fal" data-id="${h(k)}" data-l="${h(p.l)}" style="display:flex;justify-content:space-between;gap:12px"><b>${h(p.l)}</b><span class="num mut">${plur(p.n, 'dossier')}</span></button>`).join('') || '<p class="mut" style="margin-top:12px">Tout a été vérifié.</p>'}</div>
<div class="panel"><h2>Accord entre les sources</h2>${cols.filter(c => c.s == 'Croisement').map(c => `<h3 style="margin-top:18px">${h(c.l)}</h3>${cnt(c.k).map(([v, k]) => bar(v, k, n)).join('')}`).join('') || '<p class="mut" style="margin-top:12px">Choisissez une colonne de croisement dans le paramétrage.</p>'}</div>
<div class="panel"><label class="l" for="rep" style="font-size:19px">Répartition</label><select id="rep">${opt.map(f => `<option value="${h(f.k)}" ${f == rep ? 'selected' : ''}>${h(f.l)}</option>`).join('')}</select>${R10.slice(0, 12).map(([v, k]) => bar(v, k, n)).join('')}${R10.length > 12 ? `<p class="hint" style="margin-top:12px">Et ${R10.length - 12} autres valeurs, dans le tableau à télécharger.</p>` : ''}</div>
<div class="panel"><h2>Éléments renseignés</h2><p class="sm mut">Part des ${n} poses</p>${cols.map(f => [f, taux(f.k)]).sort((a, b) => a[1] - b[1]).map(([f, t]) => bar(`${f.l} (${f.s})`, t, 100, t + ' %')).join('')}</div></div>`,
  rech: () => `<div class="panel" style="margin-top:22px"><label class="l" for="term">Chercher dans tous les documents</label><input id="term" type="search" value="${h(V.term)}" placeholder="Un mot, un début de mot, une expression"><div id="found">${found()}</div></div>`};
  return `<div class="find"><div class="wrap"><div><h1>${plur(tri, 'pose')} sur ${n} ${tri > 1 ? 'retrouvées' : 'retrouvée'} dans toutes les sources</h1><p>Sources : ${h(src.join(', ') || 'aucune')}. ${plur(nal, 'point')} à vérifier, ${plur(relus, 'dossier')} relu${relus > 1 ? 's' : ''} sur ${n}.</p></div><div><div class="sq ${n > 60 ? 'dense' : ''}">${X.map(d => `<button class="${als(d).length ? 'ko' : stat(d)[0] == 'clos' ? 'ok' : ''}" data-a="dos" data-id="${h(d.id)}" aria-label="Dossier ${h(d.iep)}" title="${h(d.iep)}">${h(d.iep.slice(-2))}</button>`).join('')}</div><div class="key"><span><i style="background:#9ad5d4"></i>Relu</span><span><i style="background:#e8745b"></i>À vérifier</span><span><i></i>À relire, sans alerte</span></div></div></div></div>
<div class="wrap" style="padding-top:22px"><div style="display:flex;gap:12px;flex-wrap:wrap;justify-content:space-between">${seg('syn', [['res', 'Résultats'], ['rech', 'Recherche libre']], V.syn, 'background:light-dark(#d9ddd8,#0a100f)')}<div style="display:flex;gap:8px;flex-wrap:wrap"><a class="btn" data-dl href="/api/audits/${AID}/tableau.xlsx">Télécharger le tableau</a><a class="btn" data-dl href="/api/audits/${AID}/synthese.html" title="Chiffres seulement, sans IEP">Télécharger la synthèse</a></div></div>${parts[V.syn]()}</div>` }
};

function liste() {
  const cols = F(), q = norm(V.s.trim()), L = DS().filter(d => (V.f == 'tous' || (V.f == 'al' ? als(d).length : stat(d)[0] == V.f)) && (!V.fa || alerte(d, V.fa)) && (!q || norm([d.iep, ...cols.map(c => val(d, c.k)), D.reponses[d.id]?.com].join(' ')).includes(q)));
  const [t, s] = V.tri, cle = {iep: d => d.iep, date: d => d.date, st: d => stat(d)[1]}[t] || (d => val(d, t)), col = new Intl.Collator('fr', {numeric: true});
  return L.sort((a, b) => { const x = cle(a), y = cle(b); return !x - !y || col.compare(x, y) * s });
}

function elem(d, f) {
  const e = lire(d, f.k), v = val(d, f.k), al = alerte(d, f.k);
  if (V.k != f.k) return `<button class="er ${al ? 'al' : ''}" data-a="q" data-id="${h(f.k)}"><span>${h(f.l)}</span><b class="${v ? '' : 'none'}">${al ? I('warn') : ''}${h(v || (f.perso ? 'À remplir' : 'Absent'))}${e?.ev.length ? '<i class="hl" title="Preuve jointe"></i>' : ''}</b></button>`;
  const co = !f.perso && !f.ctl && e?.v != null;
  return `<div class="q act" id="active"><div><div class="lab">${h(f.l)}</div>${f.perso ? (f.o ? `<div class="opts">${f.o.map((x, i) => `<label><input type="radio" name="rep" id="rep${i}" value="${h(x)}" ${v == x ? 'checked' : ''}>${h(x)}</label>`).join('')}</div>` : `<textarea id="libre" rows="3" style="margin:10px 0" aria-label="${h(f.l)}" placeholder="Écrire, ou surligner un passage du document">${h(v)}</textarea>`) : `${f.ctl ? '' : `<div class="gv ${v ? '' : 'none'}">${h(v || 'Absent')}</div>`}<div class="src">${co ? `Corrigé par ${h(usr(e.ok).nom)}, valeur d'origine : ${h(d.v[f.k] || 'absente')}` : e?.ok ? `Vérifié par ${h(usr(e.ok).nom)}` : f.ctl ? '' : `Source : ${f.s}`}</div>${al || f.ctl ? `<div class="warnb">${h(al || v)}</div>` : ''}`}
${(e?.ev || []).map((x, i) => `<div class="ev"><button data-a="ev" data-i="${i}">${h(x.txt)}<small>${h(x.t)}, ${fd(x.d)}</small></button><button data-a="evx" data-i="${i}" aria-label="Retirer cette preuve">${I('x')}</button></div>`).join('')}
${V.edit && !f.perso ? `<input id="corr" value="${h(v)}" aria-label="Nouvelle valeur"><div class="foot"><button class="btn pri" data-a="cok">Enregistrer</button><button class="btn" data-a="cno">Annuler</button></div>` : f.perso ? '' : `<div class="foot">${al ? '<button class="btn pri" data-a="ok">C\'est vérifié</button>' : ''}${f.ctl ? '' : '<button class="btn" data-a="corr">Corriger</button>'}${co || e?.ok ? `<button class="btn" data-a="orig">${co ? 'Rétablir' : 'Annuler la vérification'}</button>` : ''}</div>`}</div></div>`;
}

const ordre = (a, b) => (a != CRO) - (b != CRO) || a.localeCompare(b, 'fr');
function explo(d) {
  if (!DOCS[d.iep]) return '<p class="mut" style="padding:16px">Ouverture des documents…</p>';
  const f = champ(V.k), k = kws(V.k), X = docs(d), Q = X.map(x => ({x, c: cptH(x, k).length})), n = Q.filter(r => r.c).length, q = norm(V.xs.trim());
  const L = Q.filter(r => (!V.xh || r.c) && (!q || norm(r.x.t + ' ' + r.x.c + ' ' + r.x.x).includes(q)));
  const it = (r, dt) => `<button class="fi ${V.vu.has(r.x.id) ? '' : 'neuf'}" data-a="doc" data-id="${h(r.x.id)}" ${r.x.id == V.doc ? 'aria-current="true"' : ''} title="${h(r.x.t)}, ${fd(r.x.d)}${r.x.a ? ', UF ' + h(r.x.a) : ''}">${I('file')}<span>${h(r.x.t)}</span>${r.c ? `<b class="hit">${r.c}</b>` : '<i></i>'}<small class="num">${dt ? '' : fd(r.x.d).slice(0, 5)}</small></button>`;
  const cle = V.xm == 'type' ? 'c' : 'd', G = [...new Set(L.map(r => r.x[cle]))].sort(V.xm == 'type' ? ordre : undefined).map(k => [k, L.filter(r => r.x[cle] == k)]);
  return `<div class="xh"><input id="xs" type="search" placeholder="Filtrer ${X.length > 1 ? `les ${X.length} documents` : 'les documents'}" value="${h(V.xs)}" aria-label="Filtrer les documents">${seg('xm', [['type', 'Par type'], ['date', 'Par date']], V.xm)}<label><input type="checkbox" id="xhit" ${V.xh ? 'checked' : ''}><span>Seulement les documents utiles à «&nbsp;${h(V.surl || f?.l)}&nbsp;» <b class="num">(${n})</b></span></label></div>
<div class="tree" data-keep="tree">${G.map(([k, rs]) => { const op = q || V.xh || (V.xo[k] ?? (V.xm == 'date' || rs.length <= 6)), c = rs.reduce((s, r) => s + r.c, 0); return `<button class="fo" data-a="xo" data-id="${h(k)}" data-op="${op ? 1 : 0}" aria-expanded="${!!op}">${I(op ? 'dn' : 'rt')}<span>${V.xm == 'date' ? fd(k) + (k == d.date ? ', jour de la pose' : '') : h(k)}</span>${!op && c ? `<b class="hit">${c}</b>` : '<i></i>'}<small class="num">${rs.length}</small></button>${op ? rs.map(r => it(r, V.xm == 'date')).join('') : rs.filter(r => r.x.id == V.doc).map(r => it(r)).join('')}` }).join('') || `<p class="mut" style="padding:16px">${X.length ? 'Aucun document ne correspond.' : 'Aucun document pour ce séjour dans l\'entrepôt.'}</p>`}</div>`;
}

// Preuve dans un document : positions d'origine, ou recherche du texte si le document a changé
const place = (x, v) => { if (x.x.slice(v.s, v.e) == v.txt) return v; const i = x.x.indexOf(v.txt); return i < 0 ? null : {...v, s: i, e: i + v.txt.length} };
function lecture(d) {
  if (!DOCS[d.iep]) return '';
  const X = docs(d), x = X.find(y => y.id == V.doc) || X[0]; if (!x) return '<div class="sheet"><p class="mut">Aucun document à lire pour ce séjour.</p></div>';
  const vue = x.h ? seg('vue', [['0', 'Texte'], ['1', 'Original']], V.orig ? '1' : '0') : '', plier = `<button class="ic" id="fold" data-a="fold" aria-label="Afficher ou masquer l'explorateur" title="Afficher ou masquer l'explorateur">${I('side')}</button>`;
  if (V.orig && x.h) return `<div class="bar">${plier}<span>${h(x.t)}, ${fd(x.d)}</span><span class="sp"></span><span class="mut">Pour surligner, passez au texte</span>${vue}</div><iframe class="orig" sandbox title="${h(x.t)}, mise en page d'origine" src="/api/audits/${AID}/document/${encodeURIComponent(x.id)}"></iframe>`;
  const k = kws(V.k), H = cptH(x, k), B = F(1).flatMap(z => (lire(d, z.k)?.ev || []).filter(v => v.doc == x.id).map(v => place(x, v)).filter(Boolean).map(v => ({...v, q: z.k, l: z.l})));
  V.hit = Math.min(V.hit, Math.max(0, H.length - 1));
  let o = 0; const body = x.x.split('\n').map(l => {
    const a = o, b = a + l.length; o = b + 1;
    const rang = l.includes(' | '), titre = !rang && l.length <= 70 && /[a-zà-ÿ]{3}/i.test(l) && (/:\s*$/.test(l) || (l == l.toUpperCase() && l.replace(/[^A-ZÀ-Ý]/g, '').length > 5)), m = !rang && !titre && l.match(/^[A-Za-zÀ-ÿ][^:|]{1,44}?\s?:(?=\s\S)/), fl = m ? a + m[0].length : a;
    const barres = rang ? [...l.matchAll(/\|/g)].map(z => a + z.index) : [];
    const c = [...new Set([a, b, fl, ...barres.flatMap(z => [z, z + 1]), ...H.flat(), ...B.flatMap(v => [v.s, v.e])])].filter(n => n >= a && n <= b).sort((m, n) => m - n);
    let s = ''; for (let i = 0; i < c.length - 1; i++) { let t = h(x.x.slice(c[i], c[i + 1])); if (barres.includes(c[i])) t = `<i>${t}</i>`; if (c[i + 1] <= fl) t = `<strong>${t}</strong>`; const e = B.find(v => v.s <= c[i] && v.e >= c[i + 1]), j = H.findIndex(v => v[0] <= c[i] && v[1] >= c[i + 1]); s += e ? `<mark class="e" data-a="q" data-id="${h(e.q)}" title="Preuve : ${h(e.l)}">${t}</mark>` : j >= 0 ? `<mark class="k ${j == V.hit ? 'cur' : ''}">${t}</mark>` : t }
    return titre ? `<h3 data-o="${a}">${s}</h3>` : `<p data-o="${a}" class="${rang ? 'tr' : ''}">${s || '&nbsp;'}</p>` }).join('');
  const T = X.reduce((s, y) => s + cptH(y, k).length, 0);
  return `<div class="bar">${plier}<span>${H.length ? `Passage <b class="num">${V.hit + 1} sur ${H.length}</b> <span class="mut">(${T} dans le séjour)</span>` : `<span class="mut">${k.length ? `Aucun mot-clé ici (${T} dans le séjour)` : 'Pas de mot-clé pour cet élément'}</span>`}</span>${T ? `<button class="ic" data-a="hit" data-i="-1" aria-label="Passage précédent">${I('up')}</button><button class="ic" data-a="hit" data-i="1" aria-label="Passage suivant">${I('dn')}</button>` : ''}${H.length && neg(x.x, H[V.hit][0]) ? '<span class="tag" style="margin:0">Négation probable</span>' : ''}<span class="sp"></span>${V.surl ? `<span class="chip">${h(V.surl)}<button data-a="surlx" aria-label="Ne plus surligner ce mot">${I('x')}</button></span>` : '<button class="lnk" data-a="kw">Modifier les mots-clés</button>'}${vue}</div>
<div class="sheet" data-keep="sheet"><article class="page" id="page"><div class="meta"><b>${h(x.t)}</b>${fd(x.d)}${x.a ? ', UF ' + h(x.a) : ''}</div>${body}</article></div>`;
}

function found() {
  const t = V.term.trim(); if (t.length < 2) return '<p class="mut" style="margin-top:14px">Tapez au moins deux lettres, par exemple « anticoag » ou « diabète ».</p>';
  if (!TROUVE || TROUVE.t != t) return '<p class="mut" style="margin-top:14px">Recherche…</p>';
  const r = TROUVE; return `<div style="display:flex;gap:12px;align-items:center;flex-wrap:wrap;margin:16px 0 6px"><b class="num">${plur(r.nb, 'passage')}, ${plur(r.documents, 'document')}, ${plur(r.sejours, 'séjour')}</b><span class="sp"></span>${r.nb ? `<button class="btn" data-a="termcol">${I('plus')} Créer une colonne avec ce mot</button>` : ''}</div>${r.passages.map((p, i) => `<button class="ex" data-a="goto" data-i="${i}"><span class="sm mut num">${h(p.iep)}, ${h(p.t)}, ${fd(p.d)}</span>${p.neg ? '<span class="tag">Négation probable</span>' : ''}<br><q>${h(p.p[0])}<mark class="k">${h(p.p[1])}</mark>${h(p.p[2])}</q></button>`).join('')}${r.nb > r.passages.length ? `<p class="mut" style="padding-top:12px">${r.passages.length} premiers passages affichés.</p>` : ''}`;
}
let tr; function chercher() { clearTimeout(tr); const t = V.term.trim(); $('#found').innerHTML = found(); if (t.length < 2 || TROUVE?.t == t) return; tr = setTimeout(async () => { await vider(); try { const r = await api('POST', `audits/${AID}/recherche`, {terme: t}); if (V.term.trim() != t) return; TROUVE = {...r, t}; if ($('#found')) $('#found').innerHTML = found() } catch (e) { toast(e.message) } }, 350) }

/* ---------- rendu ---------- */
function route() { if (!E.utilisateurs.some(u => u.id == U)) return 'qui'; const r = location.hash.slice(1); if (!A()) return 'audits'; return views[r] && r != 'qui' ? r : D || V.charge ? 'dossiers' : 'audits' }
let last = '', morceaux = {};
function draw(vis) {
  mem = {al: new Map()}; let r = route();
  if (r == 'dossier' && D && !cur()) { location.hash = 'dossiers'; return }
  if (r == 'dossier' && V.doc) V.vu.add(V.doc);
  const same = r == last, app = $('#app'), k = {}, m = app.scrollTop, fid = document.activeElement?.id; let ss = null; try { ss = document.activeElement?.selectionStart } catch {}
  $$('[data-keep]').forEach(e => k[e.dataset.keep] = [e.scrollTop, e.scrollLeft]);
  const a = A(), nu = r == 'qui' || r == 'audits' || !a;
  $('#nav').innerHTML = nu ? '' : [['reglages', 'Paramétrage'], ['dossiers', 'Dossiers'], ['synthese', 'Synthèse']].map(([i, l]) => `<a href="#${i}" ${i == r || i == 'dossiers' && r == 'dossier' ? 'aria-current="page"' : ''}>${l}</a>`).join('');
  $('#audbtn').hidden = nu; $('#audname').textContent = a?.nom || ''; $('#whobtn').hidden = r == 'qui'; if (r != 'qui') $('#whobtn').innerHTML = `${av(U)}<span class="n">${h(usr(U).nom)}</span>`; $('#fictif').hidden = !E.fictif;
  const html = views[r]();
  if (same && r == 'dossier' && $('.desk')) {   // remplace seulement ce qui change (le document d'origine garde sa position)
    const t = document.createElement('template'); t.innerHTML = html; const D1 = t.content.querySelector('.desk'), D0 = $('.desk'); D0.className = D1.className; D0.dataset.p = D1.dataset.p;
    for (const s of ['.dbar', '#pane', '.grid', '.exp', '.doc']) { const n = t.content.querySelector(s), x = n.outerHTML; if (morceaux[s] != x) { $('#app ' + s).replaceWith(n); morceaux[s] = x } }
  } else { app.innerHTML = html; morceaux = {} }
  if (same) { app.scrollTop = m; $$('[data-keep]').forEach(e => { const p = k[e.dataset.keep]; if (p) [e.scrollTop, e.scrollLeft] = p }); if (fid && document.activeElement?.id != fid) { const f = document.getElementById(fid); f?.focus({preventScroll: true}); try { if (ss != null) f.setSelectionRange(ss, ss) } catch {} } } else app.scrollTop = 0;
  last = r; document.title = nu ? 'Suivi DMI' : `${a.nom}, Suivi DMI`;
  if (vis == 'doc') { $('.sheet') && ($('.sheet').scrollTop = 0); $('.fi[aria-current]')?.scrollIntoView({block: 'nearest'}); $('mark.cur')?.scrollIntoView({block: 'center'}) }
  if (vis) $('#active')?.scrollIntoView({block: 'nearest'});
}
function best(d, k) {
  const X = docs(d), K = kws(k), r = X.map(x => [x, cptH(x, K).length]).filter(z => z[1]); if (r.some(z => z[0].id == V.doc)) return V.doc;
  const loin = x => Math.abs(new Date(x.d || 0) - new Date(d.date || 0)), cro = X.filter(x => x.c == CRO).sort((a, b) => loin(a) - loin(b))[0];
  return (r.sort((a, b) => (a[0].c != CRO) - (b[0].c != CRO) || (a[0].c == CRO ? loin(a[0]) - loin(b[0]) : b[1] - a[1]))[0]?.[0] || X.find(x => x.id == V.doc) || cro || X[0])?.id || '' }
function goQ(k) { const d = cur(), e = lire(d, k)?.ev[0]; V.k = k; V.surl = ''; V.hit = 0; V.edit = false; mem = {al: new Map()}; const avant = V.doc; V.doc = e && docs(d).some(x => x.id == e.doc) ? e.doc : best(d, k); draw(V.doc != avant || !V.orig ? 'doc' : 'q'); if (e) $('mark.e')?.scrollIntoView({block: 'center'}) }
async function goD(id, q) {
  await vider(); if (route() != 'dossier' && !V.liste.includes(id)) V.liste = DS().map(d => d.id);
  V.d = id; V.p = 'el'; V.xs = ''; V.doc = ''; V.surl = ''; V.edit = false; morceaux = {}; last = route() == 'dossier' ? last : ''; const d = cur();
  V.k = q || als(d)[0]?.k || (F().find(f => f.k == V.k) || F().find(f => f.k == 'LOT_CRO') || F()[0])?.k || ''; location.hash = 'dossier'; draw('q');
  await chargerDocs(d); if (V.d == id && route() == 'dossier') goQ(V.k);
}
const newP = (l, kw = []) => { const p = {k: 'p' + Date.now(), l, o: null, kw}; R().perso.push(p); saveA(0); return p.k };
const chg = () => Object.assign(V, {d: '', k: '', doc: '', s: '', f: 'tous', fa: '', tri: ['iep', 1], term: '', surl: '', pc: '', edit: false, max: 150, liste: [], set: 'disp', det: {}, err: ''});
async function ouvrir(id, r) { await vider(); AID = id; memoire.ecrire('audit', id); RUN = null; chg(); if (A().encours || A().run) V.set = 'lance'; location.hash = r || (A().run ? 'dossiers' : 'reglages'); await charger(); draw(); suivre() }

let minuteur; async function suivre() {
  clearTimeout(minuteur); const a = A(); if (!a?.encours) return;
  try { RUN = await api('GET', `audits/${a.id}/lancement`) } catch (e) { toast(e.message) }
  if (AID != a.id) return;
  if (RUN?.statut == 'termine') { await actualiser(); await charger(); toast(`Extraction terminée : ${plur(DS().length, 'pose')}`); return }
  if (route() == 'reglages' && V.set == 'lance') draw();
  if (RUN?.statut == 'erreur' || RUN?.statut == 'vide') { if (route() == 'reglages') draw(); return }
  minuteur = setTimeout(suivre, 1500);
}
// Réponses des autres membres de l'équipe
setInterval(async () => { if (!D || document.hidden || attente.size || /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName) || !$('#pop').hidden || !getSelection().isCollapsed) return; const id = AID; try { const r = await api('GET', `audits/${id}/reponses?version=${D.version}`); if (id != AID || !D || attente.size) return; if (r.version != D.version) { D.version = r.version; D.reponses = r.reponses; if (['dossiers', 'dossier', 'synthese'].includes(route())) draw() } } catch {} }, 12000);

const act = {
  open(b) { fermer(); ouvrir(b.dataset.id) }, accueil() { fermer(); location.hash = 'audits' },
  async new() { fermer(); try { const a = await api('POST', 'audits', {nom: 'Nouvel audit', reglages: {cols: DEF, perso: [], kw: {}, masques: []}}); await actualiser(); await ouvrir(a.id, 'reglages') } catch (e) { toast(e.message) } },
  user(b) { U = b.dataset.id; memoire.ecrire('utilisateur', U); fermer(); draw() }, autre() { fermer(); U = ''; draw() },
  async archiver() { const id = AID, n = A().nom; await patch(() => ({archive: true})); await actualiser(); AID = ''; D = null; location.hash = 'audits'; draw(); toast(`« ${n} » retiré de la liste. Rien n'est effacé.`, async () => { await api('PATCH', 'audits/' + id, {archive: false}); await actualiser(); draw() }) },
  set(b) { const v = b.dataset.id; if (v != 'disp' && bloquer()) return; V.err = ''; V.set = v; draw(); $('#app').scrollTop = 0; $('#etape')?.focus({preventScroll: true}); suivre() },
  dmode(b) { (C().documents ??= {}).mode = b.dataset.id; saveA(); draw() },
  pre(b) { const a = A(), p = E.prereglages.find(x => x.id == b.dataset.id), av = [a.nom, a.config, R().pre], dates = a.config.perimetre, modif = av[2] || a.config.dispositif?.nom; if (p.id == av[2]) return;
    a.config = structuredClone(p.config); if (modif && dates?.date_debut) Object.assign(a.config.perimetre ??= {}, {date_debut: dates.date_debut, date_fin: dates.date_fin}); R().pre = p.id; V.err = '';
    const n = a.config.dispositif.nom, auto = a.nom == 'Nouvel audit' || E.prereglages.some(x => x.config.dispositif.nom && a.nom.startsWith(x.config.dispositif.nom + ' ')); if (auto) a.nom = n ? `${n} ${(a.config.perimetre?.date_debut || '').slice(0, 4)}`.trim() : 'Nouvel audit';
    saveA(0); draw(); if (p.id == 'vide') $('#dn')?.focus(); if (modif) toast('Dispositif changé', () => { [a.nom, a.config, a.reglages.pre] = av; saveA(0) }) }, pc(b) { V.pc = b.dataset.id; draw() },
  cat() { const c = C(); (c.bloc ??= {}).articles_associes = [...[].concat(c.bloc.articles_associes || []), {categorie: '', regex: ''}]; draw(); $('#cn' + (c.bloc.articles_associes.length - 1)).focus() },
  catx(b) { C().bloc.articles_associes.splice(+b.dataset.i, 1); saveA(); draw() },
  chipx(b) { const inp = b.closest('#pop'), id = b.dataset.id; puces_(id, puces(id).filter((_, i) => i != b.dataset.i)); draw(); if (inp) act.kw($('[data-a=kw]')) },
  json() { try { const c = JSON.parse($('#json').value); if (!c || typeof c != 'object' || Array.isArray(c)) throw new Error('un objet est attendu'); const av = C(); A().config = c; saveA(0); draw(); toast('Configuration appliquée', () => { A().config = av; saveA(0) }) } catch (e) { toast('JSON invalide : ' + e.message) } },
  async run() { const c = C(); c.bloc && (c.bloc.articles_associes = [].concat(c.bloc.articles_associes || []).filter(x => x.categorie && x.regex)); if (bloquer()) return;
    try { saveA(0); await file; const r = await api('POST', `audits/${AID}/lancer`); A().encours = r.job; RUN = null; draw(); suivre() } catch (e) { toast(e.message) } },
  async stop() { try { await api('POST', `audits/${AID}/arreter`); A().encours = null; RUN = null; draw(); toast('Extraction arrêtée') } catch (e) { toast(e.message) } },
  async prendre(b) { try { await api('PATCH', 'audits/' + AID, {run: b.dataset.id}); await actualiser(); await charger(); if (D) toast(`${plur(DS().length, 'pose')} affichées`) } catch (e) { toast(e.message) } },
  cols(b) { pop(`<p><b>Colonnes affichées</b></p><div class="cpop">${colBox('p-')}</div>`, b.getBoundingClientRect(), b) },
  addp() { const r = route(), k = newP('Nouvelle colonne'); if (r == 'reglages') { V.pc = k; V.det.perso = true; draw(); $('#ql')?.select(); return } if (r == 'dossier') goQ(k); else draw(); pop(`<p><label class="l" for="np">Nom de la colonne</label></p><div style="padding:0 10px 10px;display:grid;gap:10px"><input id="np" value="Nouvelle colonne" data-k="${k}"><p class="hint" style="padding:0;margin:0">Elle reste vide jusqu'à ce que vous la remplissiez. Réponses et mots-clés se règlent dans le paramétrage.</p><button class="btn pri" data-a="closep">Terminer</button></div>`, {left: innerWidth / 2 - 145, bottom: 120, top: 120}); $('#np').select() },
  closep() { fermer(); draw() },
  delp() { const P = R().perso, p = P.find(x => x.k == V.pc) || P[0], i = P.indexOf(p); P.splice(i, 1); V.pc = ''; saveA(0); draw(); toast('Colonne supprimée', () => { P.splice(i, 0, p); saveA(0) }) },
  pane(b) { V.p = b.dataset.id; draw('doc') }, fold() { V.min = !V.min; draw() }, vue(b) { V.orig = b.dataset.id == '1'; draw(V.orig ? '' : 'doc') },
  dos(b) { V.liste = route() == 'dossiers' ? liste().map(d => d.id) : DS().map(d => d.id); goD(b.dataset.id, b.dataset.q) },
  doc(b) { V.doc = b.dataset.id; V.hit = 0; V.p = 'doc'; draw('doc') }, q(b) { goQ(b.dataset.id) }, surlx() { goQ(V.k) },
  voisin(b) { goD(V.liste[V.liste.indexOf(V.d) + +b.dataset.i]) },
  fil(b) { V.f = b.dataset.id; V.max = 150; draw() }, fal(b) { V.fa = b.dataset.id; V.fal = b.dataset.l; V.f = 'tous'; V.s = ''; V.max = 150; location.hash = 'dossiers' }, fax() { V.fa = ''; draw() }, suite() { V.max += 150; draw() },
  tri(b) { V.tri = [b.dataset.id, V.tri[0] == b.dataset.id ? -V.tri[1] : 1]; draw() }, xm(b) { V.xm = b.dataset.id; draw() }, xo(b) { V.xo[b.dataset.id] = b.dataset.op != '1'; draw() },
  hit(b) { const X = [...docs(cur())].sort((a, b) => ordre(a.c, b.c) || a.d.localeCompare(b.d)), k = kws(V.k), L = X.flatMap(x => cptH(x, k).map((_, i) => [x.id, i])), s = +b.dataset.i, o = X.findIndex(x => x.id == V.doc); let j = L.findIndex(l => l[0] == V.doc && l[1] == V.hit); if (j < 0) { j = L.findIndex(l => X.findIndex(x => x.id == l[0]) > o); j = j < 0 ? 0 : j; if (s < 0) j-- } else j += s; [V.doc, V.hit] = L[(j + L.length) % L.length]; draw('doc') },
  ok() { const d = cur(), k = V.k, u = retourR(d, k); enr(d.id, k, {...copie(d, k), ok: U}); draw(); const n = als(d)[0]; if (n) goQ(n.k); toast('Point vérifié', u) },
  corr() { V.edit = true; draw('q'); $('#corr').select() }, cno() { V.edit = false; draw() },
  cok() { const d = cur(), k = V.k, u = retourR(d, k); enr(d.id, k, {...copie(d, k), v: $('#corr').value.trim(), ok: U}); V.edit = false; draw(); toast('Correction enregistrée', u) },
  orig() { const d = cur(), k = V.k, u = retourR(d, k), x = copie(d, k); delete x.v; delete x.ok; enr(d.id, k, x); draw(); toast('Valeur d\'origine rétablie', u) },
  disc() { const a = ans(V.d); a.disc = !a.disc; enrD(V.d); draw() }, reopen() { ans(V.d).lu = null; enrD(V.d); draw() },
  clos() { const id = V.d, a = ans(id), av = {lu: a.lu, disc: a.disc}, L = V.liste, i = L.indexOf(id); a.lu = U; a.disc = false; enrD(id); const n = [...L.slice(i + 1), ...L.slice(0, i)].find(x => !D.reponses[x]?.lu); if (n) goD(n); else location.hash = 'synthese'; toast('Dossier relu', () => { Object.assign(ans(id), av); enrD(id) }) },
  ev(b) { const d = cur(), e = lire(d, V.k).ev[+b.dataset.i]; if (!docs(d).some(x => x.id == e.doc)) { toast('Ce document n\'est pas affiché dans l\'explorateur.'); return } V.doc = e.doc; V.p = 'doc'; V.orig = false; draw('doc'); $$('mark.e').find(m => m.dataset.id == V.k && e.txt.includes(m.textContent))?.scrollIntoView({block: 'center'}) },
  evx(b) { const d = cur(), k = V.k, u = retourR(d, k), x = copie(d, k); x.ev.splice(+b.dataset.i, 1); enr(d.id, k, x); draw(); toast('Preuve retirée', u) },
  kw(b) { pop(`<p><b>Mots-clés</b><br><span class="sm mut">${h(champ(V.k)?.l)}</span></p><div style="padding:4px 10px 10px">${chips('k-' + V.k)}<p class="hint" style="padding:6px 0 0">Valable pour tous les dossiers de cet audit.</p></div>`, b.getBoundingClientRect(), b); $('#pop input').focus() },
  termcol() { const t = V.term.trim(); newP(maj(t), [t]); toast(`Colonne « ${maj(t)} » ajoutée au tableau`) }, syn(b) { V.syn = b.dataset.id; draw(); if (V.syn == 'rech') $('#term').focus() },
  async goto(b) { const p = TROUVE.passages[+b.dataset.i], t = TROUVE.t, L = DS().filter(d => d.iep == p.iep), loin = d => Math.abs(new Date(d.date || 0) - new Date(p.d || 0)), d = L.sort((a, b) => loin(a) - loin(b))[0]; V.liste = DS().map(x => x.id); await goD(d.id); const c = R().perso.find(x => x.kw.includes(t)); if (c) V.k = c.k; V.surl = t; V.doc = p.doc; V.hit = p.rang; V.p = 'doc'; V.orig = false; draw('doc') },
  preuve(b) { const {doc, s, e, x} = sel, d = cur(), k = b.dataset.id == '+' ? newP('Nouvelle colonne') : b.dataset.id; mem = {al: new Map()}; const f = champ(k), u = retourR(d, k), r = copie(d, k), txt = x.x.slice(s, e); r.ev.push({doc, s, e, txt, t: x.t, d: x.d}); if (f.perso && !f.o) { r.v = r.v || txt.replace(/\s*\n\s*/g, ' '); r.ok = U } enr(d.id, k, r); V.k = k; V.edit = false; getSelection().removeAllRanges(); $('#pop').hidden = true; draw('q'); toast(`Preuve ajoutée à « ${f.l} »`, u) },
  selkw() { const t = sel.x.x.slice(sel.s, sel.e).trim(), id = 'k-' + V.k; if (!puces(id).includes(t)) puces_(id, [...puces(id), t]); getSelection().removeAllRanges(); $('#pop').hidden = true; draw(); toast(`« ${t} » ajouté aux mots-clés`) }
};

/* ---------- événements ---------- */
document.addEventListener('click', async e => {
  const l = e.target.closest('a[data-dl]'); if (l && attente.size) { e.preventDefault(); await vider(); location.href = l.href; return }
  const b = e.target.closest('[data-a]'); if (b) { if (b.matches('mark') && !getSelection().isCollapsed) return; act[b.dataset.a]?.(b) } else if (!e.target.closest('.pop,#whobtn,#audbtn') && !$('#pop').hidden && getSelection().isCollapsed) { const np = $('#np'); $('#pop').hidden = true; if (np) draw() } });
$('#whobtn').onclick = e => pop(`<p class="sm mut">Changer de personne</p>${E.utilisateurs.map(u => `<button class="it" data-a="user" data-id="${h(u.id)}">${av(u.id)}<span><b>${h(u.nom)}</b>${u.role ? `<br><span class="sm mut">${h(u.role)}</span>` : ''}</span></button>`).join('')}<button class="it" data-a="autre">${I('plus')} Quelqu'un d'autre</button>`, e.currentTarget.getBoundingClientRect(), e.currentTarget);
$('#audbtn').onclick = e => pop(`<p class="sm mut">Changer d'audit</p>${E.audits.map(a => `<button class="it" data-a="open" data-id="${a.id}"><span><b>${h(a.nom)}</b><br><span class="sm mut">${h(a.config.dispositif?.nom || 'Dispositif à définir')}</span></span></button>`).join('')}<button class="it" data-a="new">${I('plus')} Nouvel audit</button><button class="it" data-a="accueil">Tous les audits</button>`, e.currentTarget.getBoundingClientRect(), e.currentTarget);
document.addEventListener('submit', async e => { e.preventDefault(); if (e.target.id == 'fqui') try { const u = await api('POST', 'utilisateurs', {nom: $('#qn').value, role: $('#qr').value}); U = u.id; memoire.ecrire('utilisateur', U); await actualiser(); draw() } catch (x) { toast(x.message) } });
document.addEventListener('change', e => {
  const t = e.target;
  if (t.name == 'rep') { enr(V.d, V.k, {...copie(cur(), V.k), v: t.value, ok: U}); draw() }
  else if (t.dataset.col) { const k = t.dataset.col, r = R(); r.cols = t.checked ? [...r.cols, k] : r.cols.filter(x => x != k); saveA(); if (route() != 'reglages') draw() }
  else if (t.dataset.type) { const k = t.dataset.type, r = R(); r.masques = t.checked ? r.masques.filter(x => x != k) : [...r.masques, k]; TROUVE = null; saveA() }
  else if (t.dataset.porte) { const c = C(), k = t.dataset.porte; if (k == 'bloc') (c.bloc ??= {}).actif = t.checked; else (c.entree ??= {})[k] = t.checked; saveA() }
  else if (t.id == 'xhit') { V.xh = t.checked; draw() } else if (t.id == 'rep') { V.rep = t.value; draw() }
  else if ((t.id == 'd1' || t.id == 'd2') && t.value) { (C().perimetre ??= {})[t.id == 'd1' ? 'date_debut' : 'date_fin'] = t.value; saveA() }
  else if (t.id == 'iep') { (C().entree ??= {}).iep = [...new Set(t.value.split(/[^A-Za-z0-9]+/).filter(Boolean))]; saveA(); draw() }
  else if (t.id == 'qo') { const o = [...new Set(t.value.split('\n').map(s => s.trim()).filter(Boolean))]; (R().perso.find(x => x.k == V.pc) || R().perso[0]).o = o.length ? o : null; saveA() } });
document.addEventListener('toggle', e => { const k = e.target.dataset?.det; if (k) V.det[k] = e.target.open }, true);
let ts; const plusTard = f => { clearTimeout(ts); ts = setTimeout(f, 160) };
document.addEventListener('input', e => {
  const t = e.target;
  if (t.id == 'ls') { V.s = t.value; V.max = 150; plusTard(draw) } else if (t.id == 'xs') { V.xs = t.value; plusTard(draw) }
  else if (t.id == 'libre') enr(V.d, V.k, {...copie(cur(), V.k), v: t.value || undefined, ok: t.value ? U : undefined}, 600)
  else if (t.id == 'com') { ans(V.d).com = t.value; enrD(V.d, 600) }
  else if (t.id == 'np') { R().perso.find(p => p.k == t.dataset.k).l = t.value.trim() || 'Sans nom'; saveA() }
  else if (t.id == 'ql') { (R().perso.find(x => x.k == V.pc) || R().perso[0]).l = t.value.trim() || 'Sans nom'; saveA(); $('.gl [aria-current]').textContent = t.value }
  else if (t.id == 'an') { A().nom = t.value.trim() || 'Sans nom'; $('#audname').textContent = A().nom; saveA() }
  else if (t.id == 'dn') { (C().dispositif ??= {}).nom = t.value.trim(); if (V.err == 'dn') { V.err = ''; t.removeAttribute('aria-invalid'); $('#err-dn')?.remove() } saveA() }
  else if (t.dataset.cat) { C().bloc.articles_associes[+t.dataset.cat][t.dataset.j] = t.value; saveA() }
  else if (t.id == 'term') { V.term = t.value; chercher() } });
document.addEventListener('keydown', e => {
  const t = e.target;
  if (t.dataset?.chip && (e.key == 'Enter' || e.key == ',')) { e.preventDefault(); ajouterPuce(t, true); return }
  if (e.key == 'Enter' && t.id == 'corr') act.cok(); if (e.key == 'Enter' && t.id == 'np') act.closep(); if (e.key == 'Escape' && !$('#pop').hidden) { fermer(); draw() } });
function ajouterPuce(t, focus) { const id = t.dataset.chip, v = t.value.split(/[,;\n]/).map(s => s.trim()).filter(s => s && !puces(id).includes(s)), inp = t.closest('#pop'); t.value = ''; if (v.length) puces_(id, [...puces(id), ...v]); if (!focus) { if (v.length) draw(); return } draw(); if (inp) act.kw($('[data-a=kw]')); else document.getElementById('chip-' + id)?.focus() }
// un terme tapé puis abandonné sans Entrée est gardé
document.addEventListener('focusout', e => { const t = e.target; if (t.dataset?.chip && t.value.trim() && t.isConnected) setTimeout(() => t.value.trim() && ajouterPuce(t), 150) });

let sel = null;
const pos = (n, o) => { const p = (n.nodeType == 1 ? n : n.parentElement).closest('[data-o]'); if (!p) return null; const r = document.createRange(); r.setStart(p, 0); r.setEnd(n, o); return +p.dataset.o + r.toString().replace(/^\u00a0$/, '').length };
function choisir() {
  const g = getSelection(); if (g.isCollapsed || !$('#page')?.contains(g.getRangeAt(0).startContainer)) return; const r = g.getRangeAt(0), x = docs(cur()).find(y => y.id == V.doc); let s = pos(r.startContainer, r.startOffset), e = pos(r.endContainer, r.endOffset); if (s == null || !x) return; if (e == null) e = (x.x + '\n').indexOf('\n', s);
  while (s < e && /\s/.test(x.x[s])) s++; while (e > s && /\s/.test(x.x[e - 1])) e--; if (e - s < 2) return; sel = {doc: x.id, s, e, x};
  const c = champ(V.k), l = [c, ...F().filter(f => f.perso && f.k != V.k)].filter(Boolean);
  pop(`<p class="sm mut">Garder ce passage pour</p>${l.map((q, i) => `<button class="it" data-a="preuve" data-id="${h(q.k)}">${i ? h(q.l) : `<b>${h(q.l)}</b>`}</button>`).join('')}<button class="it" data-a="preuve" data-id="+">${I('plus')} Nouvelle colonne</button>${e - s < 40 && !V.k.startsWith('ctl:') ? '<button class="it lnk" data-a="selkw">Ajouter aux mots-clés</button>' : ''}`, r.getBoundingClientRect()) }
document.addEventListener('pointerup', e => { if (route() == 'dossier' && !e.target.closest?.('.pop')) setTimeout(choisir, 10) });
document.addEventListener('keyup', e => { if (e.key == 'Shift' && route() == 'dossier') choisir() });
document.addEventListener('scroll', e => { const t = e.target; if (t.id == 'tw' && V.max < DS().length && t.scrollTop + t.clientHeight > t.scrollHeight - 300 && liste().length > V.max) { V.max += 150; draw() } }, true);
addEventListener('hashchange', async () => { if (!$('#np')) $('#pop').hidden = true; if (route() == last) return; const r = route(); if (r == 'audits') { await vider(); await actualiser().catch(() => {}) } draw(r == 'dossier' ? 'doc' : ''); if (r == 'reglages') suivre() });

try { await actualiser(); if (A() && location.hash != '#audits') { if (location.hash == '#dossier') location.hash = 'dossiers'; if (A().encours) suivre(); await charger() } draw() } catch (e) { $('#app').innerHTML = `<div class="wrap"><p class="err">${h('Impossible de joindre l\'application. ' + e.message)}</p></div>` }
