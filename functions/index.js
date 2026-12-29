// Meghna Marketing backend (Google Cloud Function, europe-west2).
// Keys never leave Google: Google Maps (Places API New) is called with the
// project's own built-in service identity, not an API key.
//
// POST /localSeo   Authorization: Bearer <Firebase ID token>
//   body: { "uid": "<client uid>" }   (omit uid = yourself)
// Who may run it:
//   - the client for themselves (max once per 30 minutes)
//   - the owner and managers for any client
//   - staff for clients assigned to them
// Result is written to users/{uid}: seoReport, seoReportAt, seoStatus, seoLastRun.

const functions = require('@google-cloud/functions-framework');
const admin = require('firebase-admin');
const { GoogleAuth } = require('google-auth-library');

admin.initializeApp();
const db = admin.firestore();
const gauth = new GoogleAuth({ scopes: ['https://www.googleapis.com/auth/cloud-platform'] });

const OWNER = 'orbhiker@gmail.com';
const ALLOWED_ORIGINS = ['https://orbhiker-cell.github.io', 'https://meghna-marketing.web.app', 'https://meghna-marketing.firebaseapp.com', 'http://localhost:5050'];
const SEARCH = 'https://places.googleapis.com/v1/places:searchText';
const GRID = 5;
const HALF_MI = 1.0;
const BIAS_M = 400;
const CLIENT_COOLDOWN_MS = 30 * 60 * 1000;

let cachedToken = null;
let cachedProject = null;
async function token() {
  if (cachedToken && cachedToken.exp > Date.now() + 60000) return cachedToken.value;
  const client = await gauth.getClient();
  const t = await client.getAccessToken();
  cachedProject = cachedProject || (await gauth.getProjectId());
  cachedToken = { value: t.token, exp: Date.now() + 45 * 60 * 1000 };
  return cachedToken.value;
}

async function places(url, { body, mask, method = 'POST' }) {
  const headers = {
    Authorization: `Bearer ${await token()}`,
    'X-Goog-User-Project': cachedProject,
    'X-Goog-FieldMask': mask,
  };
  if (body) headers['Content-Type'] = 'application/json';
  const res = await fetch(url, { method, headers, body: body ? JSON.stringify(body) : undefined });
  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Google Maps error ${res.status}: ${text.slice(0, 300)}`);
  }
  return res.json();
}

const search = async (body, mask) => (await places(SEARCH, { body, mask })).places || [];
const details = (id, mask) =>
  places(`https://places.googleapis.com/v1/places/${encodeURIComponent(id)}`, { method: 'GET', mask })
    .catch(() => ({}));

function grid(lat, lng) {
  const mlat = 69.0, mlng = 69.0 * Math.cos((lat * Math.PI) / 180);
  const step = (2 * HALF_MI) / (GRID - 1), half = (GRID - 1) / 2;
  const pts = [];
  for (let r = 0; r < GRID; r++)
    for (let c = 0; c < GRID; c++)
      pts.push([lat + ((half - r) * step) / mlat, lng + ((c - half) * step) / mlng]);
  return pts;
}

function profileScore(p) {
  const rating = p.rating || 0, reviews = p.userRatingCount || 0, photos = (p.photos || []).length;
  const checks = [
    ['Website linked', !!p.websiteUri, 15, 'Add your website to your Google profile.'],
    ['Phone number', !!p.nationalPhoneNumber, 10, 'Add a phone number.'],
    ['Opening hours', !!p.regularOpeningHours, 15, 'Add full opening hours, and holiday hours.'],
    ['Description', !!p.editorialSummary, 10, 'Write a business description with your main products or services and your area.'],
    ['10+ photos', photos >= 10, 15, 'Upload more photos: your work or products, inside, outside, team (aim for 10+, add new ones weekly).'],
    ['Rating 4.5+', rating >= 4.5, 15, 'Ask happy customers for reviews and reply to every review.'],
    ['100+ reviews', reviews >= 100, 20, 'Use a QR card on tables and receipts to get more reviews.'],
  ];
  return { score: checks.reduce((s, c) => s + (c[1] ? c[2] : 0), 0), checks };
}

const region = (c) => (/^[A-Z]{2}$/.test(String(c || '')) ? String(c) : 'GB');

async function runCheck(business, area, keywordsIn, country) {
  const rc = region(country);
  const found = await search({ textQuery: `${business} ${area}`, regionCode: rc }, 'places.id');
  if (!found.length) throw new Error(`Could not find "${business}" near "${area}" on Google Maps.`);
  const p = await details(found[0].id,
    'id,displayName,formattedAddress,location,rating,userRatingCount,websiteUri,nationalPhoneNumber,' +
    'regularOpeningHours,photos,primaryTypeDisplayName,editorialSummary,businessStatus,reviews');
  const tid = p.id || found[0].id;
  const name = (p.displayName && p.displayName.text) || business;
  const { latitude: lat, longitude: lng } = p.location;
  const kind = ((p.primaryTypeDisplayName && p.primaryTypeDisplayName.text) || 'business').toLowerCase();
  const all = (Array.isArray(keywordsIn) ? keywordsIn : String(keywordsIn || '').split(','))
    .map((s) => String(s).trim().slice(0, 60)).filter(Boolean)
    .filter((s, i, a) => a.findIndex((x) => x.toLowerCase() === s.toLowerCase()) === i).slice(0, 30);
  let kw = all.slice(0, 4); // main keywords: full map grid
  if (!kw.length) kw = [kind, `${kind} near me`, `best ${kind}`];
  const extra = all.slice(4); // the rest: position at the business location

  const { score, checks } = profileScore(p);
  const pts = grid(lat, lng);
  const wins = {};
  const ranks = {};
  const seen = {}; // keyword -> place id -> rank at each spot (for the reach map)
  for (const k of kw) {
    const row = [];
    const sk = (seen[k] = {});
    let spot = 0;
    for (let i = 0; i < pts.length; i += 5) {
      const batch = pts.slice(i, i + 5).map(([a, b]) =>
        search({
          textQuery: k, regionCode: rc, pageSize: 20,
          locationBias: { circle: { center: { latitude: a, longitude: b }, radius: BIAS_M } },
        }, 'places.id').catch(() => []));
      for (const res of await Promise.all(batch)) {
        const ids = res.map((x) => x.id);
        ids.slice(0, 3).forEach((id) => (wins[id] = (wins[id] || 0) + 1));
        ids.forEach((id, j) => { (sk[id] = sk[id] || new Array(pts.length).fill(0))[spot] = j + 1; });
        spot++;
        const at = ids.indexOf(tid);
        row.push(at >= 0 ? at + 1 : null);
      }
    }
    ranks[k] = row;
  }
  // Extra keywords: one search each, centred on the business.
  const centre = Math.floor(pts.length / 2);
  const keywordRanks = kw.map((k) => ({ k, rank: ranks[k][centre] ?? null, main: true }));
  for (let i = 0; i < extra.length; i += 5) {
    const res = await Promise.all(extra.slice(i, i + 5).map((k) =>
      search({ textQuery: k, regionCode: rc, pageSize: 20,
        locationBias: { circle: { center: { latitude: lat, longitude: lng }, radius: BIAS_M } } }, 'places.id')
        .then((r) => ({ k, rank: (() => { const at = r.map((x) => x.id).indexOf(tid); return at >= 0 ? at + 1 : null; })(), main: false }))
        .catch(() => ({ k, rank: null, main: false }))));
    keywordRanks.push(...res);
  }
  const total = pts.length * kw.length;
  let top3 = 0, top10 = 0;
  for (const k of kw) for (const r of ranks[k]) { if (r && r <= 3) top3++; if (r && r <= 10) top10++; }
  const mapScore = total ? Math.round((100 * top3) / total) : 0;

  const topIds = Object.keys(wins).sort((a, b) => wins[b] - wins[a]).slice(0, 8);
  const comp = await Promise.all(topIds.map(async (id) => {
    const d = await details(id, 'id,displayName,rating,userRatingCount,location');
    const loc = d.location || (id === tid ? { latitude: lat, longitude: lng } : null);
    return {
      name: (d.displayName && d.displayName.text) || id, rating: d.rating, reviews: d.userRatingCount, spots: wins[id], you: id === tid,
      lat: loc ? loc.latitude : null, lng: loc ? loc.longitude : null,
      grid: Object.fromEntries(kw.map((k) => [k, (seen[k] && seen[k][id]) || new Array(pts.length).fill(0)])),
    };
  }));

  const md = [`# Local SEO check: ${name}`, '', p.formattedAddress || area,
    `Checked ${new Date().toISOString().slice(0, 10)}`, '', '## Scores', '',
    `- **Google profile: ${score}/100**`,
    `- **Map visibility: ${mapScore}/100** (top 3 in ${top3} of ${total} map spots, top 10 in ${top10})`,
    '', '## Google profile', '',
    `- Rating: ${p.rating || '–'} from ${p.userRatingCount || 0} reviews`,
    `- Photos: ${(p.photos || []).length}`, ''];
  for (const [n, ok, pts2, tip] of checks) md.push(`- ${ok ? '✅' : '❌'} ${n} (${ok ? pts2 : 0}/${pts2})${ok ? '' : `: ${tip}`}`);
  md.push('', '## Map ranking', '',
    'Position in Google Maps at 25 spots about 1 mile (1.6 km) around you (1 = top, – = not in top 20).', '');
  const labels = ['North', '', 'Middle', '', 'South'];
  for (const k of kw) {
    md.push(`### "${k}"`, '', '| | West | | Centre | | East |', '|---|---|---|---|---|---|');
    for (let r = 0; r < GRID; r++)
      md.push(`| ${labels[r]} | ${ranks[k].slice(r * GRID, r * GRID + GRID).map((x) => (x == null ? '–' : x)).join(' | ')} |`);
    md.push('');
  }
  md.push('## All keywords', '', 'Position on Google Maps searched from your location (1 = top, – = not in top 20).', '',
    '| Keyword | Position |', '|---|---|');
  for (const r of keywordRanks) md.push(`| ${r.k}${r.main ? ' ★' : ''} | ${r.rank == null ? '–' : r.rank} |`);
  md.push('');
  md.push('## Local competitors', '', 'Who shows in the top 3 most often across these searches.', '',
    '| Business | Top-3 spots | Rating | Reviews |', '|---|---|---|---|');
  for (const c of comp) md.push(`| ${c.you ? `**${c.name} (you)**` : c.name} | ${c.spots} | ${c.rating || '–'} | ${c.reviews || 0} |`);
  const todo = checks.filter((c) => !c[1]).map((c) => c[3]);
  if (mapScore < 50) {
    todo.push('Post on your Google profile every week (offers, products, services, events) to climb the map.');
    todo.push('Make sure your name, address and phone are exactly the same on your website, Facebook, Apple Maps, Bing, Yelp, TripAdvisor and delivery apps.');
  }
  md.push('', '## What to do next', '');
  if (todo.length) todo.forEach((t, i) => md.push(`${i + 1}. ${t}`));
  else md.push('Great work: keep posting weekly and replying to every review.');
  const data = {
    placeId: tid, name, address: p.formattedAddress || '', kind,
    website: p.websiteUri || '', phone: p.nationalPhoneNumber || '',
    hours: (p.regularOpeningHours && p.regularOpeningHours.weekdayDescriptions) || [],
    about: (p.editorialSummary && p.editorialSummary.text) || '',
    profileScore: score, mapScore, top3, top10, total, keywordRanks,
    rating: p.rating || null, reviews: p.userRatingCount || 0,
    keywords: kw,
    ranks: Object.fromEntries(kw.map((k) => [k, ranks[k].map((x) => x || 0)])),
    competitors: comp.map((c) => ({ name: c.name, rating: c.rating || null, reviews: c.reviews || 0, spots: c.spots, you: c.you,
      lat: c.lat, lng: c.lng, grid: c.grid })),
    center: { lat, lng },
    gridPts: pts.flat(),
    you: { lat, lng, grid: Object.fromEntries(kw.map((k) => [k, ranks[k].map((x) => x || 0)])) },
    latestReviews: (p.reviews || []).slice(0, 5).map((r) => ({
      id: String(r.name || '').split('/').pop() || '',
      author: (r.authorAttribution && r.authorAttribution.displayName) || 'Customer',
      rating: r.rating || 0,
      text: String((r.text && r.text.text) || (r.originalText && r.originalText.text) || '').slice(0, 1500),
      when: r.relativePublishTimeDescription || '',
      at: r.publishTime || '',
    })),
    reviewLink: `https://search.google.com/local/writereview?placeid=${tid}`,
  };
  return { md: md.join('\n'), data };
}

// Compares this week's competitors with last week's and writes plain alerts.
function competitorAlerts(prev, data) {
  if (!prev || !Array.isArray(prev.competitors)) return [];
  const alerts = [];
  const me = data.competitors.find((c) => c.you);
  const mySpots = me ? me.spots : 0;
  const before = Object.fromEntries(prev.competitors.map((c) => [c.name, c]));
  const prevMe = prev.competitors.find((c) => c.you);
  const prevMySpots = prevMe ? prevMe.spots : 0;
  for (const c of data.competitors) {
    if (c.you) continue;
    const b = before[c.name];
    if (c.spots > mySpots && (!b || b.spots <= prevMySpots)) {
      alerts.push(`${c.name} moved above you on the map (top 3 in ${c.spots} spots vs your ${mySpots}).`);
    }
    if (b && (c.reviews || 0) - (b.reviews || 0) >= 5) {
      alerts.push(`${c.name} got ${(c.reviews || 0) - (b.reviews || 0)} new reviews since the last check.`);
    }
  }
  if (typeof prev.mapScore === 'number') {
    const d = data.mapScore - prev.mapScore;
    if (d <= -10) alerts.push(`Your map visibility dropped by ${-d} points. Time for fresh posts and reviews.`);
    if (d >= 10) alerts.push(`Good news: your map visibility went up by ${d} points.`);
  }
  return alerts.slice(0, 8);
}

async function logActivity(ref, text, by = 'system') {
  try {
    await ref.collection('activity').add({ text: String(text).slice(0, 300), by, byName: by === 'system' ? 'Automatic' : by, at: admin.firestore.FieldValue.serverTimestamp() });
  } catch (_) {}
}

// Runs the check for one client and saves the report, the heatmap data,
// competitor alerts and a history point (users/{uid}/seoHistory/{yyyy-mm-dd}).
// AI picks search keywords people use to find this kind of business here.
async function suggestKeywords(u, have = []) {
  const { biz, area, type } = bizInfo(u);
  if (!area) throw new Error('no area');
  const gq = (((u.gscData || {}).topQueries) || []).slice(0, 15).map((q) => q.q).filter(Boolean);
  const prompt = [
    `List 20 Google search keywords that local customers type to find a ${type} like "${biz}" in ${area}` +
      (u.seoCountry ? ` (country code ${region(u.seoCountry)})` : '') + '.',
    'Mix: the main service, "near me" searches, "best ..." searches, specific dishes/products/services they offer, and the area name.',
    'Short (2 to 5 words), lower case, in the language customers there search in. No brand names of other businesses.',
    gq.length ? `Searches that already bring people to their website: ${gq.join('; ')}.` : '',
    have.length ? `Already chosen (do not repeat): ${have.join('; ')}.` : '',
    'Reply with only a JSON array of strings.',
  ].filter(Boolean).join('\n');
  const r = await gemini(prompt, { search: true, temperature: 0.3 });
  const m = String(r.text || '').match(/\[[\s\S]*\]/);
  let list = [];
  try { list = JSON.parse(m ? m[0] : '[]'); } catch (_) { list = []; }
  const seen = new Set(have.map((x) => String(x).toLowerCase()));
  return list.map((x) => String(x).trim().toLowerCase().slice(0, 60))
    .filter((x) => x.length > 1 && !seen.has(x) && seen.add(x)).slice(0, 20);
}

functions.http('aiKeywords', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`aik_${x.ref.id}`, 10))) return res.status(429).json({ error: 'You can do this 10 times a day. Please try tomorrow.' });
  const have = Array.isArray(x.b.have) ? x.b.have.map(String).slice(0, 30) : [];
  try {
    const keywords = await suggestKeywords(x.u, have);
    return res.json({ keywords });
  } catch (e) {
    console.error('aiKeywords', e.message);
    return res.status(e.message === 'no area' ? 400 : 500).json({ error: e.message === 'no area' ? 'Add the business area first.' : 'Could not suggest keywords right now. Please try again.' });
  }
});

async function checkAndSave(ref, u, by = 'system') {
  // Fewer than 10 keywords: let AI fill up to 12 so every client is tracked properly.
  try {
    const cur = Array.isArray(u.seoKeywordList) ? u.seoKeywordList.map(String) : String(u.seoKeywords || '').split(',').map((s) => s.trim()).filter(Boolean);
    if (cur.length < 10 && u.seoBusiness && String(u.seoArea || '').length >= 2) {
      const more = await suggestKeywords(u, cur);
      const list = [...cur, ...more].slice(0, Math.min(keywordLimit(u), Math.max(12, cur.length)));
      if (list.length > cur.length) {
        await ref.set({ seoKeywordList: list, seoKeywords: list.slice(0, 4).join(', ').slice(0, 200), seoKeywordsAuto: true }, { merge: true });
        u = { ...u, seoKeywordList: list };
        await logActivity(ref, `AI added ${list.length - cur.length} search keywords to track (now ${list.length}).`);
      }
    }
  } catch (e) { console.error('auto keywords', ref.id, e.message); }
  const business = String(u.seoBusiness || '').slice(0, 100);
  const area = String(u.seoArea || '').slice(0, 120);
  await ref.set({ seoStatus: 'running', seoLastRun: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
  try {
    const list = Array.isArray(u.seoKeywordList) && u.seoKeywordList.length ? u.seoKeywordList.slice(0, keywordLimit(u)) : String(u.seoKeywords || '');
    const { md, data } = await runCheck(business, area, list, u.seoCountry);
    const now = admin.firestore.FieldValue.serverTimestamp();
    const alerts = competitorAlerts(u.seoData, data);
    const seen = new Set(((u.seoData && u.seoData.latestReviews) || []).map((r) => r.id));
    for (const r of data.latestReviews || []) {
      if (r.rating && r.rating <= 2 && !seen.has(r.id)) {
        alerts.unshift(`New ${r.rating}-star review from ${r.author}. Reply soon: open Reviews for an AI reply.`);
      }
    }
    await ref.set({ seoReport: md.slice(0, 19000), seoReportAt: now, seoStatus: 'ready', seoData: data, seoAlerts: alerts }, { merge: true });
    const day = new Date().toISOString().slice(0, 10);
    await ref.collection('seoHistory').doc(day).set({
      at: now, profileScore: data.profileScore, mapScore: data.mapScore,
      top3: data.top3, top10: data.top10, total: data.total,
      rating: data.rating, reviews: data.reviews, alerts,
      competitors: data.competitors,
    });
    await logActivity(ref, `Local SEO check done: map ${data.mapScore}/100, profile ${data.profileScore}/100.`, by);
    await addAlerts(ref, alerts, 'seo');
  } catch (e) {
    await ref.set({ seoStatus: 'failed' }, { merge: true });
    throw e;
  }
}

async function roleOf(email) {
  if (email === OWNER) return 'owner';
  const t = await db.collection('team').doc(email).get();
  if (t.exists && t.get('active') === true) return t.get('role') === 'manager' ? 'manager' : 'staff';
  return 'client';
}

functions.http('localSeo', async (req, res) => {
  aiUid = null;
  const origin = req.get('Origin') || '';
  if (ALLOWED_ORIGINS.includes(origin)) {
    res.set('Access-Control-Allow-Origin', origin);
    res.set('Vary', 'Origin');
  }
  res.set('Access-Control-Allow-Headers', 'Authorization, Content-Type');
  res.set('Access-Control-Allow-Methods', 'POST, OPTIONS');
  if (req.method === 'OPTIONS') return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });

  let caller;
  try {
    const idToken = (req.get('Authorization') || '').replace(/^Bearer\s+/i, '');
    caller = await admin.auth().verifyIdToken(idToken);
  } catch (e) {
    return res.status(401).json({ error: 'Please sign in again.' });
  }
  if (!caller.email_verified) return res.status(403).json({ error: 'Please confirm your email first.' });
  const email = (caller.email || '').toLowerCase();
  const target = (req.body && typeof req.body.uid === 'string' && req.body.uid) || caller.uid;
  if (!/^[A-Za-z0-9]{10,40}$/.test(target)) return res.status(400).json({ error: 'Bad request.' });

  const ref = db.collection('users').doc(target);
  const snap = await ref.get();
  if (!snap.exists) return res.status(404).json({ error: 'Client not found.' });
  const u = snap.data();

  const role = await roleOf(email);
  const allowed = target === caller.uid || role === 'owner' || role === 'manager' ||
    (role === 'staff' && (u.assignedTo || '') === email);
  if (!allowed) return res.status(403).json({ error: 'You are not allowed to run this check.' });

  if (target === caller.uid && role === 'client' && u.seoLastRun &&
      Date.now() - u.seoLastRun.toMillis() < CLIENT_COOLDOWN_MS) {
    return res.status(429).json({ error: 'You can run a new check every 30 minutes. Please try again later.' });
  }
  const business = String(u.seoBusiness || '').slice(0, 100);
  const area = String(u.seoArea || '').slice(0, 120);
  if (business.length < 2 || area.length < 2) {
    return res.status(400).json({ error: 'Add the business name and area first.' });
  }

  try {
    await checkAndSave(ref, u, email);
    return res.json({ ok: true });
  } catch (e) {
    console.error('localSeo failed', target, e.message);
    return res.status(500).json({ error: e.message.startsWith('Could not find') ? e.message : 'The check failed. Please try again in a few minutes.' });
  }
});


// Weekly automatic tracking for every client with Local SEO set up.
// Private: only Cloud Scheduler (with the project's service identity) can call it.


// ---------------------------------------------------------------------------
// Shared helpers for the new endpoints.
function cors(req, res, methods = 'POST, OPTIONS', anyOrigin = false) {
  aiUid = null; // a new request: forget the last client's AI choice
  const origin = req.get('Origin') || '';
  if (anyOrigin || ALLOWED_ORIGINS.includes(origin)) {
    res.set('Access-Control-Allow-Origin', anyOrigin ? '*' : origin);
    res.set('Vary', 'Origin');
  }
  res.set('Access-Control-Allow-Headers', 'Authorization, Content-Type, X-Firebase-AppCheck');
  res.set('Access-Control-Allow-Methods', methods);
  return req.method === 'OPTIONS';
}

async function caller(req) {
  const idToken = (req.get('Authorization') || '').replace(/^Bearer\s+/i, '');
  const c = await admin.auth().verifyIdToken(idToken);
  // App Check: proves the call comes from the real app. Watch mode for now (logs only);
  // set APPCHECK_ENFORCE=1 on the functions to refuse calls without a valid token.
  {
    // Sent in the JSON body (_ac) so no endpoint needs extra CORS headers; header also accepted.
    const ac = (req.body && typeof req.body._ac === 'string' && req.body._ac) || req.get('X-Firebase-AppCheck');
    let status = 'missing';
    if (ac) {
      try { await admin.appCheck().verifyToken(ac); status = 'ok'; } catch (_) { status = 'bad'; }
    }
    console.log(`appcheck=${status}`);
    if (status !== 'ok' && process.env.APPCHECK_ENFORCE === '1') throw new Error('Please refresh the app and try again.');
  }
  // Demo visitors (anonymous sign-in) can look around but never run anything on the server.
  if (c.firebase && c.firebase.sign_in_provider === 'anonymous') throw new Error('This is a demo. Sign up free to use this.');
  return { uid: c.uid, email: (c.email || '').toLowerCase(), verified: !!c.email_verified };
}

// Simple daily limit stored in Firestore (per IP or per user).
async function underLimit(key, max) {
  const day = new Date().toISOString().slice(0, 10);
  const ref = db.collection('limits').doc(`${day}_${key}`.replace(/[^A-Za-z0-9_.:-]/g, '_').slice(0, 150));
  return db.runTransaction(async (t) => {
    const s = await t.get(ref);
    const n = s.exists ? s.get('n') : 0;
    if (n >= max) return false;
    t.set(ref, { n: n + 1, day }, { merge: true });
    return true;
  });
}

// Hand a use back when the run failed on our side, so a broken run does not use up the day.
async function giveBack(key) {
  const day = new Date().toISOString().slice(0, 10);
  const ref = db.collection('limits').doc(`${day}_${key}`.replace(/[^A-Za-z0-9_.:-]/g, '_').slice(0, 150));
  await ref.set({ n: admin.firestore.FieldValue.increment(-1) }, { merge: true }).catch(() => {});
}

// ---------------------------------------------------------------------------
// Free Health Check for new leads (public page, no login).
// POST { business, area }             -> profile score and tips
// POST { lead: { business, area, name, phone, email, score } } -> saves a lead
functions.http('healthCheck', async (req, res) => {
  aiUid = null;
  if (cors(req, res, 'POST, OPTIONS', true)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const ip = (req.get('x-forwarded-for') || req.ip || 'x').split(',')[0].trim();
  const b = req.body || {};
  try {
    if (b.lead) {
      const l = b.lead;
      const clean = (v, n) => String(v || '').trim().slice(0, n);
      const lead = {
        business: clean(l.business, 100), area: clean(l.area, 120), name: clean(l.name, 100),
        phone: clean(l.phone, 30), email: clean(l.email, 200), score: Number(l.score) || null,
        status: 'new', at: admin.firestore.FieldValue.serverTimestamp(),
      };
      if (!lead.phone && !lead.email) return res.status(400).json({ error: 'Add a phone number or email.' });
      if (!(await underLimit(`lead_${ip}`, 5))) return res.status(429).json({ error: 'Too many requests today.' });
      await db.collection('leads').add(lead);
      return res.json({ ok: true });
    }
    const business = String(b.business || '').trim().slice(0, 100);
    const area = String(b.area || '').trim().slice(0, 120);
    if (business.length < 2 || area.length < 2) return res.status(400).json({ error: 'Enter the business name and area.' });
    if (!(await underLimit(`hc_${ip}`, 8))) return res.status(429).json({ error: 'You have used today\'s free checks. Please try tomorrow.' });
    const found = await search({ textQuery: `${business} ${area}`, regionCode: region(b.country) }, 'places.id');
    if (!found.length) return res.status(404).json({ error: `Could not find "${business}" near "${area}" on Google Maps.` });
    const p = await details(found[0].id,
      'id,displayName,formattedAddress,rating,userRatingCount,websiteUri,nationalPhoneNumber,regularOpeningHours,photos,editorialSummary');
    const { score, checks } = profileScore(p);
    return res.json({
      name: (p.displayName && p.displayName.text) || business,
      address: p.formattedAddress || '', rating: p.rating || null, reviews: p.userRatingCount || 0,
      score, checks: checks.map(([n, ok, pts, tip]) => ({ name: n, ok, points: ok ? pts : 0, max: pts, tip: ok ? '' : tip })),
    });
  } catch (e) {
    console.error('healthCheck failed', e.message);
    return res.status(500).json({ error: 'The check failed. Please try again in a few minutes.' });
  }
});

// ---------------------------------------------------------------------------
// AI caption writer for the content calendar (Gemini on Google Cloud, no key).
// POST { uid, topic, tone }  Authorization: Bearer <Firebase ID token>
const AI_MODEL = process.env.AI_MODEL || 'gemini-3-flash-preview';
functions.http('aiCaption', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  let c;
  try { c = await caller(req); } catch (_) { return res.status(401).json({ error: 'Please sign in again.' }); }
  if (!c.verified) return res.status(403).json({ error: 'Please confirm your email first.' });
  const b = req.body || {};
  const target = (typeof b.uid === 'string' && b.uid) || c.uid;
  if (!/^[A-Za-z0-9]{10,40}$/.test(target)) return res.status(400).json({ error: 'Bad request.' });
  const snap = await db.collection('users').doc(target).get();
  if (!snap.exists) return res.status(404).json({ error: 'Client not found.' });
  const u = snap.data();
  const role = await roleOf(c.email);
  const allowed = target === c.uid || role === 'owner' || role === 'manager' || (role === 'staff' && (u.assignedTo || '') === c.email);
  if (!allowed) return res.status(403).json({ error: 'Not allowed.' });
  if (!(await underLimit(`ai_${c.uid}`, 40))) return res.status(429).json({ error: 'Daily caption limit reached. Try tomorrow.' });
  const topic = String(b.topic || '').trim().slice(0, 300);
  const tone = String(b.tone || 'friendly').slice(0, 30);
  if (topic.length < 3) return res.status(400).json({ error: 'Describe the post first.' });
  const biz = String(u.seoBusiness || u.name || 'our business').slice(0, 100);
  const area = String(u.seoArea || '').slice(0, 120);
  const type = String(u.businessType || (u.seoData && u.seoData.kind) || 'local business').slice(0, 60);
  const prompt = `Write one social media caption for ${biz}, a ${type}${area ? ` in ${area}` : ''}.\n` +
    `Post is about: ${topic}\nTone: ${tone}.\n` +
    'Rules: 40-80 words, warm and human, no em dashes, at most 2 emojis, end with a short call to action ' +
    '(book, order or visit), then a new line with 3 relevant hashtags including one for the area. ' +
    'Do not invent prices, offers or awards that are not in the description. Reply with the caption only.';
  try {
    await token();
    const url = `https://aiplatform.googleapis.com/v1/projects/${cachedProject}/locations/global/publishers/google/models/${AI_MODEL}:generateContent`;
    const r = await fetch(url, {
      method: 'POST',
      headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ contents: [{ role: 'user', parts: [{ text: prompt }] }], generationConfig: { temperature: 0.8, maxOutputTokens: 2048 } }),
    });
    if (!r.ok) throw new Error(`AI ${r.status}: ${(await r.text()).slice(0, 300)}`);
    const j = await r.json();
    const text = (((j.candidates || [])[0] || {}).content || {}).parts?.map((p) => p.text || '').join('').trim();
    if (!text) throw new Error('empty AI reply');
    return res.json({ caption: text.replace(/\u2014/g, ',') });
  } catch (e) {
    console.error('aiCaption failed', e.message);
    return res.status(500).json({ error: 'Could not write a caption right now. Please try again.' });
  }
});

// ---------------------------------------------------------------------------
// Help assistant: answers questions about signing in and using the app.
// Works before login too (for sign-in problems). No keys on devices.
const HELP_GUIDE = `You are the friendly help assistant inside the Meghna Marketing app,
a local marketing service for every kind of business (restaurants, salons, clinics,
shops, trades and more). Answer in short, simple steps. Use the same language the
person writes in. Never ask for, accept or repeat passwords, codes or card numbers.
If you do not know, or the person wants a human, tell them to tap "Message the team"
or use WhatsApp from this help window.

HOW TO SIGN UP AND SIGN IN
- Open the app link and tap "Continue with Google", or type email and a password and tap "Create account".
- Password: at least 10 characters with a capital letter, a small letter and a number.
- After creating an account, open the confirmation email (check spam/junk) and tap the link, then come back and tap "I've confirmed".
- If saving the profile says "Missing or insufficient permissions", sign out and sign back in, then save again.
- Forgot password: on the sign-in screen type the email and tap "Forgot password?", then use the email link.
- "Remember me" keeps you signed in for 30 days on that device. Without it you are signed out after 30 minutes idle.
- App Lock (menu > App Lock) can add Face ID / fingerprint / 6-digit PIN on top of the login.
- To use it like an app: iPhone/iPad Safari > Share > Add to Home Screen. Android Chrome > menu > Install app.
- Log out: menu (three lines) > Log out.

CLIENT SCREENS
- My Services: tick the services you want; the team is notified automatically.
- Local SEO: add business name, area and search words, tap the check. Shows a map heatmap of where you appear in the Google Maps top 3, your Google profile score out of 100, nearby competitors, and what to fix. It re-checks automatically every Monday.
- Content Calendar: the team plans posts with captions; tap a post to Approve or Ask for changes. You can also suggest a post.
- Messages: chat with your marketing team; you get an instant automatic reply and the team answers soon.
- Monthly Report: your map visibility, rating, reviews and posts compared with last month; Download PDF.
- Review QR Card: printable cards that take customers straight to your Google review page.
- Connect Accounts: steps to give the team manager access to your Google Business Profile and social pages without sharing passwords.
- Language & Clock: choose app language and world clocks. Theme: colours. My Profile: name and phone.

TEAM AND OWNER
- Team members see only the clients assigned to them, in Customers and My Tasks.
- The owner manages plans, team, leads and the free Health Check link.

Keep answers under 120 words unless the person asks for more detail.`;

functions.http('aiHelp', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const ip = (req.get('x-forwarded-for') || req.ip || 'x').split(',')[0].trim();
  if (!(await underLimit(`help_${ip}`, 60))) {
    return res.status(429).json({ error: 'Too many questions today. Please message the team instead.' });
  }
  const b = req.body || {};
  const msgs = (Array.isArray(b.messages) ? b.messages : []).slice(-10)
    .map((m) => ({ role: m && m.role === 'model' ? 'model' : 'user', text: String((m && m.text) || '').slice(0, 1000) }))
    .filter((m) => m.text.trim());
  if (!msgs.length || msgs[msgs.length - 1].role !== 'user') return res.status(400).json({ error: 'Ask a question.' });
  const where = b.signedIn ? 'The person is signed in.' : 'The person is NOT signed in yet (on the sign-in screen).';
  try {
    await token();
    const url = `https://aiplatform.googleapis.com/v1/projects/${cachedProject}/locations/global/publishers/google/models/${AI_MODEL}:generateContent`;
    const r = await fetch(url, {
      method: 'POST',
      headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: `${HELP_GUIDE}\n\n${where}` }] },
        contents: msgs.map((m) => ({ role: m.role, parts: [{ text: m.text }] })),
        generationConfig: { temperature: 0.3, maxOutputTokens: 2048 },
      }),
    });
    if (!r.ok) throw new Error(`AI ${r.status}: ${(await r.text()).slice(0, 300)}`);
    const j = await r.json();
    const text = (((j.candidates || [])[0] || {}).content || {}).parts?.map((p) => p.text || '').join('').trim();
    if (!text) throw new Error('empty AI reply');
    return res.json({ reply: text.replace(/—/g, ',') });
  } catch (e) {
    console.error('aiHelp failed', e.message);
    return res.status(500).json({ error: 'Help is busy right now. Please message the team.' });
  }
});

// ---------------------------------------------------------------------------
// One-click "Connect Google": the client signs in to Google and allows access.
// The OAuth client ID and secret live only in Secret Manager (never on devices
// or in code). The client's refresh token is stored in secure/{uid}, which the
// database rules close to everyone (only this server can read it).
const CONNECT_URL = 'https://europe-west2-meghna-marketing.cloudfunctions.net/googleConnect';
const APP_URL = 'https://meghna-marketing.web.app/';
const GOOGLE_SCOPES = [
  'https://www.googleapis.com/auth/business.manage',
  'https://www.googleapis.com/auth/webmasters.readonly',
  'https://www.googleapis.com/auth/analytics.readonly',
  'openid', 'email',
];

const secretCache = {};
async function secret(name) {
  if (secretCache[name]) return secretCache[name];
  await token();
  const r = await fetch(`https://secretmanager.googleapis.com/v1/projects/${cachedProject}/secrets/${name}/versions/latest:access`,
    { headers: { Authorization: `Bearer ${await token()}` } });
  if (!r.ok) throw new Error(`secret ${name} not set up (${r.status})`);
  const j = await r.json();
  secretCache[name] = Buffer.from(j.payload.data, 'base64').toString('utf8').trim();
  return secretCache[name];
}

// POST (signed in) -> { url } to open Google's consent screen.
functions.http('googleConnectStart', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  // The client connects their own account, or the owner/team connects for a client (body.uid).
  const x = await clientFor(req, res);
  if (!x) return;
  const c = { uid: x.ref.id };
  let clientId;
  try { clientId = await secret('google-oauth-client-id'); } catch (e) {
    return res.status(503).json({ error: 'Google connect is not switched on yet. Please use the steps below for now.' });
  }
  const state = require('crypto').randomBytes(24).toString('hex');
  await db.collection('oauthStates').doc(state).set({ uid: c.uid, at: admin.firestore.FieldValue.serverTimestamp() });
  const p = new URLSearchParams({
    client_id: clientId, redirect_uri: CONNECT_URL, response_type: 'code',
    scope: GOOGLE_SCOPES.join(' '), access_type: 'offline', prompt: 'consent',
    include_granted_scopes: 'true', state,
  });
  return res.json({ url: `https://accounts.google.com/o/oauth2/v2/auth?${p}` });
});

// Google sends the person back here after they allow (or deny) access.
functions.http('googleConnect', async (req, res) => {
  aiUid = null;
  const back = (status) => res.redirect(302, `${APP_URL}?google=${status}`);
  const { code, state, error } = req.query || {};
  if (error) return back('cancelled');
  if (!code || !state || !/^[a-f0-9]{48}$/.test(String(state))) return back('failed');
  try {
    const sref = db.collection('oauthStates').doc(String(state));
    const s = await sref.get();
    if (!s.exists) return back('expired');
    const uid = s.get('uid');
    const at = s.get('at');
    await sref.delete();
    if (at && Date.now() - at.toMillis() > 15 * 60 * 1000) return back('expired');
    const body = new URLSearchParams({
      code: String(code), client_id: await secret('google-oauth-client-id'),
      client_secret: await secret('google-oauth-client-secret'),
      redirect_uri: CONNECT_URL, grant_type: 'authorization_code',
    });
    const r = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body,
    });
    const t = await r.json();
    if (!r.ok || !t.refresh_token) throw new Error(`token exchange ${r.status} ${t.error || 'no refresh token'}`);
    let gEmail = '';
    try {
      const info = JSON.parse(Buffer.from(String(t.id_token).split('.')[1], 'base64url').toString());
      gEmail = String(info.email || '');
    } catch (_) {}
    await db.collection('secure').doc(uid).set({
      googleRefreshToken: t.refresh_token, googleScopes: String(t.scope || ''), googleEmail: gEmail,
      googleConnectedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    await db.collection('users').doc(uid).set({
      connections: { google: true },
      connectionsUpdated: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    await logActivity(db.collection('users').doc(uid), `Google connected in one click${gEmail ? ` (${gEmail})` : ''}.`);
    // Start setting up straight away: read the Business Profile in the background.
    try {
      await db.collection('users').doc(uid).set({
        onboardSeen: false,
        onboard: { stage: 'reading', startedAt: admin.firestore.FieldValue.serverTimestamp(), steps: { profile: 'running' } },
      }, { merge: true });
      await enqueueOne('onboard', uid);
    } catch (e) { console.error('onboard start', uid, e.message); }
    return back('connected');
  } catch (e) {
    console.error('googleConnect failed', e.message);
    return back('failed');
  }
});

// ---------------------------------------------------------------------------
// Facebook and Instagram (Meta) connect: the client logs in with Facebook,
// picks their Page (and its Instagram business account), and we can then post
// for them and read their results. App secret lives in Secret Manager.
const META_APP_ID = '3819502618198117';
const META_CONFIG_ID = '1775376440229947';
const META_CONNECT_URL = 'https://europe-west2-meghna-marketing.cloudfunctions.net/metaConnect';
const GRAPH = 'https://graph.facebook.com';

async function graph(path, token, params = {}, method = 'GET') {
  const q = new URLSearchParams({ ...params, access_token: token });
  const r = method === 'GET'
    ? await fetch(`${GRAPH}/${path}?${q}`)
    : await fetch(`${GRAPH}/${path}`, { method, headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: q });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || j.error) throw new Error(`graph ${path.split('?')[0]} ${r.status} ${(j.error && j.error.message) || ''}`.slice(0, 300));
  return j;
}

functions.http('metaConnectStart', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  const state = require('crypto').randomBytes(24).toString('hex');
  await db.collection('oauthStates').doc(state).set({ uid: x.ref.id, kind: 'meta', at: admin.firestore.FieldValue.serverTimestamp() });
  const p = new URLSearchParams({ client_id: META_APP_ID, redirect_uri: META_CONNECT_URL, config_id: META_CONFIG_ID, response_type: 'code', state });
  return res.json({ url: `https://www.facebook.com/dialog/oauth?${p}` });
});

functions.http('metaConnect', async (req, res) => {
  aiUid = null;
  const back = (status) => res.redirect(302, `${APP_URL}?meta=${status}`);
  const { code, state, error } = req.query || {};
  if (error) return back('cancelled');
  if (!code || !state || !/^[a-f0-9]{48}$/.test(String(state))) return back('failed');
  try {
    const sref = db.collection('oauthStates').doc(String(state));
    const s = await sref.get();
    if (!s.exists || s.get('kind') !== 'meta') return back('expired');
    const uid = s.get('uid');
    const at = s.get('at');
    await sref.delete();
    if (at && Date.now() - at.toMillis() > 15 * 60 * 1000) return back('expired');
    const appSecret = await secret('meta-app-secret');
    const short = await (await fetch(`${GRAPH}/oauth/access_token?${new URLSearchParams({
      client_id: META_APP_ID, client_secret: appSecret, redirect_uri: META_CONNECT_URL, code: String(code) })}`)).json();
    if (!short.access_token) throw new Error(`code exchange ${JSON.stringify(short.error || {}).slice(0, 200)}`);
    const long = await (await fetch(`${GRAPH}/oauth/access_token?${new URLSearchParams({
      grant_type: 'fb_exchange_token', client_id: META_APP_ID, client_secret: appSecret, fb_exchange_token: short.access_token })}`)).json();
    const userToken = long.access_token || short.access_token;
    const me = await graph('me', userToken, { fields: 'id,name' });
    const acc = await graph('me/accounts', userToken, { fields: 'id,name,access_token,instagram_business_account{id,username}', limit: '50' });
    const pages = (acc.data || []).map((p) => ({
      id: String(p.id), name: String(p.name || '').slice(0, 100), token: String(p.access_token || ''),
      igId: p.instagram_business_account ? String(p.instagram_business_account.id) : '',
      igUsername: p.instagram_business_account ? String(p.instagram_business_account.username || '') : '',
    }));
    const uref = db.collection('users').doc(uid);
    const u = (await uref.get()).data() || {};
    const want = String(u.seoBusiness || '').toLowerCase();
    const pick = pages.find((p) => want && p.name.toLowerCase().includes(want)) || pages[0] || null;
    await db.collection('secure').doc(uid).set({
      metaUserId: String(me.id), metaUserToken: userToken, metaPages: pages,
      metaPageId: pick ? pick.id : '', metaConnectedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    await uref.set({
      connections: { facebook: !!pick, instagram: !!(pick && pick.igId) },
      metaPage: pick ? { name: pick.name, ig: pick.igUsername } : null,
      connectionsUpdated: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    await logActivity(uref, pick
      ? `Facebook connected: ${pick.name}${pick.igUsername ? ` and Instagram @${pick.igUsername}` : ''}.`
      : 'Facebook connected, but no Page was shared. Connect again and tick the business Page.');
    if (pick) { try { await metaSync(uref); } catch (e) { console.error('meta first sync', uid, e.message); } }
    return back(pick ? 'connected' : 'nopage');
  } catch (e) {
    console.error('metaConnect failed', e.message);
    return back('failed');
  }
});

// Meta calls this when someone removes the app or asks for their data to be deleted.
functions.http('metaDeauth', async (req, res) => {
  aiUid = null;
  try {
    const sr = String((req.body && req.body.signed_request) || '');
    const [sig, payload] = sr.split('.');
    const appSecret = await secret('meta-app-secret');
    const expect = require('crypto').createHmac('sha256', appSecret).update(payload || '').digest('base64url');
    if (!sig || sig !== expect) return res.status(400).json({ error: 'bad request' });
    const data = JSON.parse(Buffer.from(payload, 'base64url').toString());
    const fbUser = String(data.user_id || '');
    const hits = await db.collection('secure').where('metaUserId', '==', fbUser).get();
    for (const d of hits.docs) {
      await d.ref.update({ metaUserToken: admin.firestore.FieldValue.delete(), metaPages: admin.firestore.FieldValue.delete(),
        metaPageId: admin.firestore.FieldValue.delete(), metaUserId: admin.firestore.FieldValue.delete() });
      await db.collection('users').doc(d.id).set({ connections: { facebook: false, instagram: false }, metaPage: null }, { merge: true });
    }
    const codeId = require('crypto').randomBytes(8).toString('hex');
    return res.json({ url: `${APP_URL}privacy.html`, confirmation_code: codeId });
  } catch (e) {
    console.error('metaDeauth', e.message);
    return res.status(400).json({ error: 'bad request' });
  }
});

// Reads this month's Facebook Page and Instagram results into socialStats.
async function metaSync(uref) {
  const sec = (await db.collection('secure').doc(uref.id).get()).data() || {};
  const page = (sec.metaPages || []).find((p) => p.id === sec.metaPageId);
  if (!page || !page.token) return 'not connected';
  // This month so far; in the first 7 days of a month also finish last month, so every month has full numbers.
  const now = new Date();
  const ranges = [[now.toISOString().slice(0, 7), Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1), now.getTime()]];
  if (now.getUTCDate() <= 7) {
    const ps = Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - 1, 1);
    ranges.push([new Date(ps).toISOString().slice(0, 7), ps, Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)]);
  }
  for (const [month, s, e] of ranges) await metaSyncMonth(uref, page, month, Math.floor(s / 1000), Math.floor(e / 1000));
  return 'ok';
}

async function metaSyncMonth(uref, page, month, since, until) {
  const sumMetric = async (path, token, metric, extra = {}) => {
    try {
      const j = await graph(path, token, { metric, period: 'day', since: String(since), until: String(until), ...extra });
      const m = (j.data || [])[0];
      if (!m) return null;
      if (m.total_value && typeof m.total_value.value === 'number') return m.total_value.value;
      return (m.values || []).reduce((a, v) => a + (typeof v.value === 'number' ? v.value : 0), 0);
    } catch (_) { return null; }
  };
  const save = async (platform, f) => {
    const doc = { month, platform, by: 'auto', at: admin.firestore.FieldValue.serverTimestamp() };
    const past = month !== new Date().toISOString().slice(0, 7); // follower count is "now", keep last month's as it was
    for (const [k, v] of Object.entries(f)) if (typeof v === 'number' && !(past && k === 'followers')) doc[k] = Math.round(v);
    await uref.collection('socialStats').doc(`${month}_${platform}`).set(doc, { merge: true });
  };
  // Facebook Page
  let fb = {};
  try { fb = await graph(page.id, page.token, { fields: 'followers_count,fan_count' }); } catch (e) { console.error('fb page', e.message); }
  const fbReach = await sumMetric(`${page.id}/insights`, page.token, 'page_impressions_unique') ?? await sumMetric(`${page.id}/insights`, page.token, 'page_media_view');
  const fbEng = await sumMetric(`${page.id}/insights`, page.token, 'page_post_engagements');
  await save('facebook', { followers: fb.followers_count ?? fb.fan_count, reach: fbReach, engagement: fbEng });
  // Instagram business account
  if (page.igId) {
    let ig = {};
    try { ig = await graph(page.igId, page.token, { fields: 'followers_count,media_count' }); } catch (e) { console.error('ig', e.message); }
    const reach = await sumMetric(`${page.igId}/insights`, page.token, 'reach', { metric_type: 'total_value' });
    const eng = await sumMetric(`${page.igId}/insights`, page.token, 'total_interactions', { metric_type: 'total_value' });
    const clicks = await sumMetric(`${page.igId}/insights`, page.token, 'profile_links_taps', { metric_type: 'total_value' });
    await save('instagram', { followers: ig.followers_count, reach, engagement: eng, clicks });
  }
}

// Google Business Profile views and actions per month -> socialStats/{month}_google.
const GBP_VIEWS = ['BUSINESS_IMPRESSIONS_DESKTOP_MAPS', 'BUSINESS_IMPRESSIONS_DESKTOP_SEARCH', 'BUSINESS_IMPRESSIONS_MOBILE_MAPS', 'BUSINESS_IMPRESSIONS_MOBILE_SEARCH'];
const GBP_ACTIONS = ['WEBSITE_CLICKS', 'CALL_CLICKS', 'BUSINESS_DIRECTION_REQUESTS'];
async function googleReachSync(uref, u) {
  const sec = (await db.collection('secure').doc(uref.id).get()).data() || {};
  if (!sec.googleRefreshToken) return 'not connected';
  const at = await googleAccess(sec.googleRefreshToken);
  const { location } = await findLocation(at, sec, u);
  const locId = String(location).split('/').pop();
  const now = new Date();
  const start = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - (now.getUTCDate() <= 7 ? 1 : 0), 1));
  const q = new URLSearchParams();
  for (const m of [...GBP_VIEWS, ...GBP_ACTIONS]) q.append('dailyMetrics', m);
  q.set('dailyRange.start_date.year', String(start.getUTCFullYear()));
  q.set('dailyRange.start_date.month', String(start.getUTCMonth() + 1));
  q.set('dailyRange.start_date.day', '1');
  q.set('dailyRange.end_date.year', String(now.getUTCFullYear()));
  q.set('dailyRange.end_date.month', String(now.getUTCMonth() + 1));
  q.set('dailyRange.end_date.day', String(now.getUTCDate()));
  const r = await fetch(`https://businessprofileperformance.googleapis.com/v1/locations/${locId}:fetchMultiDailyMetricsTimeSeries?${q}`, {
    headers: { Authorization: `Bearer ${at}` },
  });
  if (!r.ok) throw new Error(`gbp performance ${r.status}: ${(await r.text()).slice(0, 200)}`);
  const j = await r.json();
  const byMonth = {};
  for (const block of j.multiDailyMetricTimeSeries || []) {
    for (const s of block.dailyMetricTimeSeries || []) {
      const kind = GBP_VIEWS.includes(s.dailyMetric) ? 'reach' : 'clicks';
      for (const v of (s.timeSeries || {}).datedValues || []) {
        const d = v.date || {};
        const ym = `${d.year}-${String(d.month).padStart(2, '0')}`;
        const o = byMonth[ym] || (byMonth[ym] = { reach: 0, clicks: 0 });
        o[kind] += Number(v.value) || 0;
      }
    }
  }
  for (const [month, v] of Object.entries(byMonth)) {
    await uref.collection('socialStats').doc(`${month}_google`).set({
      month, platform: 'google', reach: Math.round(v.reach), clicks: Math.round(v.clicks), by: 'auto', at: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
  }
  return 'ok';
}

// Posts due posts to Facebook and Instagram for clients who connected Meta.
async function publishMeta(today, isDue) {
  let posted = 0, failed = 0;
  const secs = await db.collection('secure').where('metaPageId', '>', '').get();
  const from = new Date(Date.now() - 3 * 86400000).toISOString().slice(0, 10);
  for (const s of secs.docs) {
    const sec = s.data();
    const page = (sec.metaPages || []).find((p) => p.id === sec.metaPageId);
    if (!page || !page.token) continue;
    const uref = db.collection('users').doc(s.id);
    const u = (await uref.get()).data() || {};
    if (u.paused === true || trialEnded(u) || !planAllows(u, 'social')) continue;
    const docs = (await uref.collection('posts').where('date', '>=', from).where('date', '<=', today).get()).docs
      .filter((d) => ['approved', 'posted'].includes(d.get('status')) && d.get('source') !== 'github')
      .filter(isDue);
    for (const d of docs) {
      const p = d.data();
      const ch = Array.isArray(p.channels) ? p.channels : ['google'];
      const done = p.postedTo || {};
      const text = String(p.caption || p.topic || '').slice(0, 2200);
      const upd = {};
      if (ch.includes('facebook') && !done.facebook) {
        try {
          if (p.photoUrl) await graph(`${page.id}/photos`, page.token, { url: p.photoUrl, caption: text }, 'POST');
          else await graph(`${page.id}/feed`, page.token, { message: text }, 'POST');
          upd['postedTo.facebook'] = true; posted++;
        } catch (e) { failed++; console.error('fb post', s.id, e.message); }
      }
      if (ch.includes('instagram') && !done.instagram && page.igId && p.photoUrl) {
        try {
          const c = await graph(`${page.igId}/media`, page.token, { image_url: p.photoUrl, caption: text }, 'POST');
          await new Promise((r) => setTimeout(r, 4000));
          await graph(`${page.igId}/media_publish`, page.token, { creation_id: c.id }, 'POST');
          upd['postedTo.instagram'] = true; posted++;
        } catch (e) { failed++; console.error('ig post', s.id, e.message); }
      }
      if (Object.keys(upd).length) {
        if (!ch.includes('google')) upd.status = 'posted';
        upd.updatedAt = admin.firestore.FieldValue.serverTimestamp();
        await d.ref.update(upd);
        await logActivity(uref, `Posted to ${Object.keys(upd).filter((k) => k.startsWith('postedTo.')).map((k) => k.slice(9)).join(' and ')}: "${String(p.topic || '').slice(0, 80)}".`);
      }
    }
  }
  return { posted, failed };
}

// ---------------------------------------------------------------------------
// AI posting agent: plans posts every 2 or 3 days for the next 30 days.
// POST { uid, every: 2|3, days: 30, notes }   (signed in)
functions.http('aiPlan', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  let c;
  try { c = await caller(req); } catch (_) { return res.status(401).json({ error: 'Please sign in again.' }); }
  if (!c.verified) return res.status(403).json({ error: 'Please confirm your email first.' });
  const b = req.body || {};
  const target = (typeof b.uid === 'string' && b.uid) || c.uid;
  if (!/^[A-Za-z0-9]{10,40}$/.test(target)) return res.status(400).json({ error: 'Bad request.' });
  const uref = db.collection('users').doc(target);
  const snap = await uref.get();
  if (!snap.exists) return res.status(404).json({ error: 'Client not found.' });
  const u = snap.data();
  const role = await roleOf(c.email);
  const allowed = target === c.uid || role === 'owner' || role === 'manager' || (role === 'staff' && (u.assignedTo || '') === c.email);
  if (!allowed) return res.status(403).json({ error: 'Not allowed.' });
  if (!(await underLimit(`plan_${target}`, 6))) return res.status(429).json({ error: 'Plan limit reached for today. Try tomorrow.' });

  const every = [2, 3].includes(Number(b.every)) ? Number(b.every) : 3;
  const days = Math.min(Math.max(Number(b.days) || 30, 7), 60);
  const notes = String(b.notes || '').slice(0, 300);
  // Dates: tomorrow, then every N days.
  const existing = new Set((await uref.collection('posts').get()).docs.map((d) => String(d.get('date'))));
  const dates = [];
  for (let i = 1; i <= days; i += every) {
    const d = new Date(Date.now() + i * 86400000).toISOString().slice(0, 10);
    if (!existing.has(d)) dates.push(d);
  }
  if (!dates.length) return res.json({ created: 0, every });
  // Photo library: at least 15 photos; least-used photos go first.
  const MIN_PHOTOS = 15;
  const pSnap = await uref.collection('photos').limit(300).get();
  if (pSnap.size < MIN_PHOTOS) {
    return res.status(400).json({ error: `Please upload at least ${MIN_PHOTOS} photos first (you have ${pSnap.size}). Then the AI can schedule a photo for every post.` });
  }
  const pics = pSnap.docs
    .map((d) => ({ ref: d.ref, url: d.get('url'), label: String(d.get('label') || '').slice(0, 120), n: d.get('useCount') || 0, at: d.get('at') ? d.get('at').toMillis() : 0 }))
    .filter((x) => typeof x.url === 'string' && x.url)
    .sort((a, b2) => a.n - b2.n || a.at - b2.at);
  const chosen = dates.map((_, i) => pics[i % pics.length]);
  const biz = String(u.seoBusiness || u.name || 'our business').slice(0, 100);
  const area = String(u.seoArea || '').slice(0, 120);
  const type = String(u.businessType || (u.seoData && u.seoData.kind) || 'local business').slice(0, 60);
  const prompt = `You are the social media and Google Business Profile post planner for ${biz}, a ${type}${area ? ` in ${area}` : ''}.\n` +
    `Plan ${dates.length} posts for these dates: ${dates.join(', ')}.\n` +
    `Each post already has a photo. Photo descriptions in date order (match the caption to it when given): ${chosen.map((c, i) => `${i + 1}) ${c.label || 'no description'}`).join('; ')}.\n` +
    (notes ? `Owner notes: ${notes}\n` : '') +
    'Mix the themes: best products or services, behind the scenes, team, customer favourite, helpful tip, local area or season, gentle offer reminder (no invented prices or discounts), and a review thank-you.\n' +
    'Each caption: 40-80 words, warm and human, no em dashes, at most 2 emojis, ends with a short call to action, then a new line with 3 hashtags including one for the area. Also suggest which photo to use.\n' +
    'Reply ONLY with a JSON array, one object per date in order: [{"date":"YYYY-MM-DD","topic":"short title","photo":"what photo to take","caption":"..."}]';
  try {
    await token();
    const url = `https://aiplatform.googleapis.com/v1/projects/${cachedProject}/locations/global/publishers/google/models/${AI_MODEL}:generateContent`;
    const r = await fetch(url, {
      method: 'POST',
      headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{ text: prompt }] }],
        generationConfig: { temperature: 0.9, maxOutputTokens: 8192, responseMimeType: 'application/json' },
      }),
    });
    if (!r.ok) throw new Error(`AI ${r.status}: ${(await r.text()).slice(0, 300)}`);
    const j = await r.json();
    const text = (((j.candidates || [])[0] || {}).content || {}).parts?.map((p) => p.text || '').join('').trim();
    let items = JSON.parse(text.replace(/^```json\s*|```$/g, ''));
    if (!Array.isArray(items)) throw new Error('AI did not return a list');
    const batch = db.batch();
    let n = 0;
    items.slice(0, dates.length).forEach((it, i) => {
      const date = dates[i];
      const topic = String(it.topic || 'Post').slice(0, 300);
      const caption = String(it.caption || '').replace(/—/g, ',').slice(0, 2200);
      const photo = String(it.photo || '').slice(0, 300);
      const pic = chosen[i];
      batch.set(uref.collection('posts').doc(), {
        topic, caption, date, time: '12:00', channels: ['google'], status: 'review',
        clientNote: pic ? '' : (photo ? `Photo idea: ${photo}`.slice(0, 500) : ''),
        ...(pic ? { photoUrl: String(pic.url).slice(0, 1500) } : {}),
        createdBy: 'ai', createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      if (pic) batch.update(pic.ref, { useCount: admin.firestore.FieldValue.increment(1), lastUsed: date });
      n++;
    });
    await batch.commit();
    await uref.set({ postEvery: every }, { merge: true });
    await logActivity(uref, `AI planned ${n} posts (every ${every} days).`, c.email);
    return res.json({ created: n, every });
  } catch (e) {
    console.error('aiPlan failed', e.message);
    return res.status(500).json({ error: 'Could not plan posts right now. Please try again.' });
  }
});

// ---------------------------------------------------------------------------
// Daily: publish approved posts that are due to the client's Google profile.
// Only runs for clients who connected Google (secure/{uid}). Private (Scheduler).
async function googleAccess(refreshToken) {
  const body = new URLSearchParams({
    client_id: await secret('google-oauth-client-id'),
    client_secret: await secret('google-oauth-client-secret'),
    refresh_token: refreshToken, grant_type: 'refresh_token',
  });
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body,
  });
  const t = await r.json();
  if (!r.ok) throw new Error(`refresh ${r.status} ${t.error || ''}`);
  return t.access_token;
}

async function gget(url, at) {
  const r = await fetch(url, { headers: { Authorization: `Bearer ${at}` } });
  if (!r.ok) throw new Error(`${url.split('?')[0]} ${r.status} ${(await r.text()).slice(0, 200)}`);
  return r.json();
}

async function findLocation(at, sec, u) {
  if (sec.gbpLocation && sec.gbpAccount) return { account: sec.gbpAccount, location: sec.gbpLocation };
  const accts = (await gget('https://mybusinessaccountmanagement.googleapis.com/v1/accounts', at)).accounts || [];
  const want = String(u.seoBusiness || u.name || '').toLowerCase();
  for (const a of accts) {
    const locs = (await gget(`https://mybusinessbusinessinformation.googleapis.com/v1/${a.name}/locations?readMask=name,title&pageSize=100`, at)).locations || [];
    const hit = locs.find((l) => want && String(l.title || '').toLowerCase().includes(want)) || (accts.length === 1 && locs.length === 1 ? locs[0] : null);
    if (hit) return { account: a.name, location: hit.name };
  }
  throw new Error('No matching Business Profile location found');
}

// Posts the team made wait for the client's OK (status 'review').
// - Nudge once (bell + WhatsApp if set) when a waiting post is due within 2 days.
// - If the client switched on autoApprove, a post waiting 24 hours or more is approved for them.
async function approvalSweep(today) {
  const soon = new Date(Date.now() + 2 * 86400000).toLocaleDateString('en-CA', { timeZone: 'Europe/London' });
  const dayAgo = Date.now() - 86400000;
  const users = await db.collection('users').select('autoApprove', 'paused', 'demo').get();
  for (const u of users.docs) {
    if (u.get('paused') === true || u.get('demo') === true) continue;
    const waiting = (await u.ref.collection('posts').where('status', '==', 'review').get()).docs;
    if (!waiting.length) continue;
    const auto = u.get('autoApprove') === true;
    const approved = [];
    const nudge = [];
    for (const d of waiting) {
      const p = d.data();
      const made = p.createdAt && p.createdAt.toMillis ? p.createdAt.toMillis() : 0;
      if (auto && made && made <= dayAgo) {
        await d.ref.update({ status: 'approved', autoApproved: true, updatedAt: admin.firestore.FieldValue.serverTimestamp() });
        approved.push(String(p.topic || 'post').slice(0, 60));
      } else if (!p.nudged && String(p.date || '') <= soon) {
        await d.ref.update({ nudged: true });
        nudge.push(String(p.topic || 'post').slice(0, 60));
      }
    }
    if (approved.length) {
      await logActivity(u.ref, `Auto-approved ${approved.length} post${approved.length > 1 ? 's' : ''} (no answer in 24 hours): ${approved.join('; ')}.`);
    }
    if (nudge.length) {
      await addAlerts(u.ref, [`${nudge.length} post${nudge.length > 1 ? 's are' : ' is'} waiting for your OK and due soon: ${nudge.join('; ')}. Open Content Calendar to approve${auto ? '' : ', or switch on auto-approve'}.`], 'post');
    }
  }
}

functions.http('publishPosts', async (req, res) => {
  aiUid = null;
  await refreshLaunch();
  // Runs every hour. A post goes out on its date once its time (UK time) has passed.
  const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Europe/London' });
  const nowHm = new Date().toLocaleTimeString('en-GB', { timeZone: 'Europe/London', hour: '2-digit', minute: '2-digit', hour12: false });
  const isDue = (d) => {
    const date = String(d.get('date'));
    if (date < today) return true;
    if (date > today) return false;
    const t = String(d.get('time') || '10:00');
    return t <= nowHm;
  };
  try { await approvalSweep(today); } catch (e) { console.error('approvalSweep', e.message); }
  const secure = await db.collection('secure').get();
  let posted = 0, skipped = 0, failed = 0;
  for (const s of secure.docs) {
    const sec = s.data();
    if (!sec.googleRefreshToken) continue;
    const uref = db.collection('users').doc(s.id);
    const due = (await uref.collection('posts').where('status', '==', 'approved').get()).docs
      .filter((d) => d.get('source') !== 'github') // GitHub posts these itself
      .filter(isDue);
    if (!due.length) continue;
    try {
      const u = (await uref.get()).data() || {};
      if (u.paused === true || trialEnded(u)) { skipped += due.length; continue; }
      const at = await googleAccess(sec.googleRefreshToken);
      const { account, location } = await findLocation(at, sec, u);
      await s.ref.set({ gbpAccount: account, gbpLocation: location }, { merge: true });
      const locId = location.split('/').pop();
      for (const d of due) {
        const p = d.data();
        const post = { languageCode: 'en-GB', summary: String(p.caption || p.topic).slice(0, 1500), topicType: 'STANDARD' };
        if (p.photoUrl) post.media = [{ mediaFormat: 'PHOTO', sourceUrl: p.photoUrl }];
        const r = await fetch(`https://mybusiness.googleapis.com/v4/${account}/locations/${locId}/localPosts`, {
          method: 'POST', headers: { Authorization: `Bearer ${at}`, 'Content-Type': 'application/json' }, body: JSON.stringify(post),
        });
        if (r.ok) {
          await d.ref.update({ status: 'posted', updatedAt: admin.firestore.FieldValue.serverTimestamp() });
          await logActivity(uref, `Posted to Google: "${String(p.topic).slice(0, 80)}".`);
          posted++;
        } else {
          failed++;
          console.error('post failed', s.id, r.status, (await r.text()).slice(0, 300));
        }
      }
    } catch (e) {
      skipped++;
      console.error('publish skipped', s.id, e.message);
    }
  }
  let meta = { posted: 0, failed: 0 };
  try { meta = await publishMeta(today, isDue); } catch (e) { console.error('publishMeta', e.message); }
  console.log(`publishPosts: ${posted} posted, ${failed} failed, ${skipped} skipped; meta ${meta.posted} posted, ${meta.failed} failed`);
  res.json({ posted, failed, skipped, meta });
});


// ---------------------------------------------------------------------------
// Shared: who may act for a client, and one call to Gemini.
async function clientFor(req, res) {
  let c;
  try { c = await caller(req); } catch (_) { res.status(401).json({ error: 'Please sign in again.' }); return null; }
  if (!c.verified) { res.status(403).json({ error: 'Please confirm your email first.' }); return null; }
  const b = req.body || {};
  const target = (typeof b.uid === 'string' && b.uid) || c.uid;
  if (!/^[A-Za-z0-9]{10,40}$/.test(target)) { res.status(400).json({ error: 'Bad request.' }); return null; }
  const ref = db.collection('users').doc(target);
  const snap = await ref.get();
  if (!snap.exists) { res.status(404).json({ error: 'Client not found.' }); return null; }
  const u = snap.data();
  const role = await roleOf(c.email);
  const ok = target === c.uid || role === 'owner' || role === 'manager' || (role === 'staff' && (u.assignedTo || '') === c.email);
  if (!ok) { res.status(403).json({ error: 'Not allowed.' }); return null; }
  aiUid = target;
  await refreshLaunch();
  return { c, ref, u, role, b };
}

// ===================== AI engine choice =====================
// Each request handles one client (functions run one request at a time), so the
// client being served is remembered here and their own AI key is used if they
// connected one. Otherwise the app's chosen engine (owner setting) is used.
let aiUid = null;
const aiKeyCache = {};
const AI_PROVIDERS = { openai: 'ChatGPT (OpenAI)', anthropic: 'Claude (Anthropic)', google: 'Gemini (Google)', groq: 'Groq (free tier)', mistral: 'Mistral (free tier)' };
// OpenAI-style providers with free tiers: chat address, model list address, models to prefer.
const OPENAI_STYLE = {
  groq: { chat: 'https://api.groq.com/openai/v1/chat/completions', models: 'https://api.groq.com/openai/v1/models',
    pref: [/llama-3\.3-70b/, /gpt-oss-120b/, /llama/, /./], skip: /(whisper|tts|guard|vision|embed|compound|playai)/ },
  mistral: { chat: 'https://api.mistral.ai/v1/chat/completions', models: 'https://api.mistral.ai/v1/models',
    pref: [/^mistral-small-latest$/, /^mistral-medium-latest$/, /^mistral-small/, /./], skip: /(embed|moderation|ocr|codestral|pixtral|voxtral)/ },
};

async function pickModel(provider, key) {
  const ck = `${provider}:${key.slice(-6)}`;
  if (aiKeyCache[ck] && aiKeyCache[ck].exp > Date.now()) return aiKeyCache[ck].model;
  let ids = [];
  if (provider === 'openai') {
    const j = await (await fetch('https://api.openai.com/v1/models', { headers: { Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(10000) })).json();
    if (j.error) throw new Error(j.error.message || 'bad key');
    ids = (j.data || []).map((m) => m.id).filter((id) => /^gpt-/.test(id) && !/(audio|realtime|transcribe|tts|image|search|codex|cyber|instruct|chat-latest)/.test(id));
    const pref = [/luna/, /mini/, /nano/, /./];
    for (const re of pref) { const hit = ids.filter((i) => re.test(i)).sort().reverse()[0]; if (hit) { ids = [hit]; break; } }
  } else if (OPENAI_STYLE[provider]) {
    const o = OPENAI_STYLE[provider];
    const j = await (await fetch(o.models, { headers: { Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(10000) })).json();
    if (j.error || j.message === 'Unauthorized') throw new Error((j.error && (j.error.message || j.error)) || 'bad key');
    ids = (j.data || []).map((m) => String(m.id)).filter((id) => !o.skip.test(id));
    for (const re of o.pref) { const hit = ids.filter((i) => re.test(i)).sort().reverse()[0]; if (hit) { ids = [hit]; break; } }
  } else if (provider === 'anthropic') {
    const j = await (await fetch('https://api.anthropic.com/v1/models?limit=100', { headers: { 'x-api-key': key, 'anthropic-version': '2023-06-01' }, signal: AbortSignal.timeout(10000) })).json();
    if (j.error) throw new Error(j.error.message || 'bad key');
    const all = (j.data || []).map((m) => m.id);
    ids = [all.find((i) => /haiku/.test(i)) || all.find((i) => /sonnet/.test(i)) || all[0]].filter(Boolean);
  } else {
    const j = await (await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(key)}`, { signal: AbortSignal.timeout(10000) })).json();
    if (j.error) throw new Error(j.error.message || 'bad key');
    const all = (j.models || []).filter((m) => (m.supportedGenerationMethods || []).includes('generateContent')).map((m) => String(m.name).replace('models/', ''));
    ids = [all.filter((i) => /flash/.test(i) && !/(image|tts|live|lite)/.test(i)).sort().reverse()[0] || all[0]].filter(Boolean);
  }
  if (!ids[0]) throw new Error('No usable model on this account.');
  aiKeyCache[ck] = { model: ids[0], exp: Date.now() + 6 * 3600 * 1000 };
  return ids[0];
}

async function callProvider(provider, key, prompt, { temperature = 0.7, maxTokens = 2048, json = false } = {}) {
  const model = await pickModel(provider, key);
  const ask = json ? `${prompt}\n\nReply with valid JSON only, no other text.` : prompt;
  let text = '';
  if (provider === 'openai') {
    const r = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST', signal: AbortSignal.timeout(90000),
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, messages: [{ role: 'user', content: ask }], max_completion_tokens: Math.max(maxTokens, 1024) * 2,
        ...(json ? { response_format: { type: 'json_object' } } : {}) }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`openai ${r.status}: ${((j.error || {}).message || '').slice(0, 200)}`);
    text = String((((j.choices || [])[0] || {}).message || {}).content || '');
  } else if (OPENAI_STYLE[provider]) {
    const r = await fetch(OPENAI_STYLE[provider].chat, {
      method: 'POST', signal: AbortSignal.timeout(90000),
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, messages: [{ role: 'user', content: ask }], max_tokens: maxTokens, temperature: Math.min(1, temperature),
        ...(json ? { response_format: { type: 'json_object' } } : {}) }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`${provider} ${r.status}: ${String((j.error && (j.error.message || j.error)) || j.message || '').slice(0, 200)}`);
    text = String((((j.choices || [])[0] || {}).message || {}).content || '');
  } else if (provider === 'anthropic') {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST', signal: AbortSignal.timeout(90000),
      headers: { 'x-api-key': key, 'anthropic-version': '2023-06-01', 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, max_tokens: maxTokens, temperature: Math.min(1, temperature), messages: [{ role: 'user', content: ask }] }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`anthropic ${r.status}: ${((j.error || {}).message || '').slice(0, 200)}`);
    text = (j.content || []).filter((c) => c.type === 'text').map((c) => c.text).join('');
  } else {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${encodeURIComponent(key)}`, {
      method: 'POST', signal: AbortSignal.timeout(90000), headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ contents: [{ role: 'user', parts: [{ text: ask }] }],
        generationConfig: { temperature, maxOutputTokens: maxTokens, ...(json ? { responseMimeType: 'application/json' } : {}) } }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`gemini-key ${r.status}: ${((j.error || {}).message || '').slice(0, 200)}`);
    text = ((((j.candidates || [])[0] || {}).content || {}).parts || []).map((x) => x.text || '').join('');
  }
  text = text.trim().replace(/^```(?:json)?\s*/i, '').replace(/```\s*$/, '').trim().replace(/—/g, ',');
  if (!text) throw new Error('empty AI reply');
  return { text, sources: [], engine: provider, model };
}

let aiSettingsCache = null;
async function aiEngineFor(uid) {
  // 1. The client's own key.
  if (uid) {
    const c = aiKeyCache[`u:${uid}`];
    let mine = c && c.exp > Date.now() ? c.v : undefined;
    if (mine === undefined) {
      const sd = (await db.collection('secure').doc(uid).get()).data() || {};
      const ud = sd.aiKey ? ((await db.collection('users').doc(uid).get()).data() || {}) : {};
      mine = sd.aiKey && sd.aiProvider && planAllows(ud, 'ownAi') ? { provider: sd.aiProvider, key: sd.aiKey, own: true } : null;
      aiKeyCache[`u:${uid}`] = { v: mine, exp: Date.now() + 5 * 60 * 1000 };
    }
    if (mine) return mine;
  }
  // 2. The app's engine chosen by the owner (keys in Secret Manager).
  if (!aiSettingsCache || aiSettingsCache.exp < Date.now()) {
    const d = (await db.collection('pricing').doc('ai').get()).data() || {};
    aiSettingsCache = { v: d, exp: Date.now() + 5 * 60 * 1000 };
  }
  const prov = aiSettingsCache.v.provider;
  if (['openai', 'anthropic', 'groq', 'mistral'].includes(prov)) {
    try { return { provider: prov, key: await secret(`${prov}-key`), own: false }; } catch (_) { /* not set up: use Gemini */ }
  }
  return null;
}

const LANG_NAMES = {
  en: 'English', hi: 'Hindi', ta: 'Tamil', te: 'Telugu', ml: 'Malayalam', kn: 'Kannada', mr: 'Marathi', bn: 'Bengali',
  ur: 'Urdu', pa: 'Punjabi', gu: 'Gujarati', si: 'Sinhala', ne: 'Nepali', sw: 'Swahili', ha: 'Hausa', yo: 'Yoruba',
  am: 'Amharic', id: 'Indonesian', ms: 'Malay', fil: 'Filipino', vi: 'Vietnamese', th: 'Thai', ar: 'Arabic',
  es: 'Spanish', fr: 'French', pt: 'Portuguese', zh: 'Chinese', ru: 'Russian', pl: 'Polish', tr: 'Turkish',
};
const langCache = {};
async function contentLangFor(uid) {
  if (!uid) return '';
  const c = langCache[uid];
  if (c && c.exp > Date.now()) return c.v;
  let v = '';
  try { v = String(((await db.collection('users').doc(uid).get()).data() || {}).contentLang || ''); } catch (_) { /* default */ }
  langCache[uid] = { v, exp: Date.now() + 5 * 60 * 1000 };
  return v;
}

async function gemini(prompt, opts = {}) {
  // Write in the client's chosen language (posts, replies, offers, plans).
  if (!opts.search && aiUid) {
    const lang = LANG_NAMES[await contentLangFor(aiUid)];
    if (lang && lang !== 'English') {
      prompt = `${prompt}\n\nWrite every sentence meant for customers or the business owner in ${lang}, in simple everyday words. ` +
        'Keep JSON keys, URLs, numbers, brand names and hashtags as they are.';
    }
  }
  // Web-search answers need Google's search grounding, so they always use Gemini.
  if (!opts.search) {
    let eng = null;
    try { eng = await aiEngineFor(aiUid); } catch (e) { console.error('ai engine', e.message); }
    if (eng) {
      try { return await callProvider(eng.provider, eng.key, prompt, opts); } catch (e) {
        console.error(`ai ${eng.provider}${eng.own ? ' (client key)' : ''} failed, using Gemini`, e.message);
        if (eng.own && aiUid) {
          await db.collection('users').doc(aiUid).set({ aiOwn: { error: String(e.message).slice(0, 160), at: admin.firestore.FieldValue.serverTimestamp() } }, { merge: true }).catch(() => {});
        }
      }
    }
  }
  try {
    return await geminiCore(prompt, opts);
  } catch (e) {
    // Writing jobs (not Google searches) fall back to a free-tier AI if one is set up.
    if (opts.search) throw e;
    for (const p of ['groq', 'mistral']) {
      let key;
      try { key = await secret(`${p}-key`); } catch (_) { continue; }
      try { return await callProvider(p, key, prompt, opts); } catch (e2) { console.error(`backup ${p} failed`, e2.message); }
    }
    throw e;
  }
}

async function geminiCore(prompt, { search = false, temperature = 0.7, maxTokens = 2048, json = false } = {}) {
  await token();
  const url = `https://aiplatform.googleapis.com/v1/projects/${cachedProject}/locations/global/publishers/google/models/${AI_MODEL}:generateContent`;
  const body = { contents: [{ role: 'user', parts: [{ text: prompt }] }], generationConfig: { temperature, maxOutputTokens: maxTokens } };
  if (search) body.tools = [{ googleSearch: {} }];
  if (json) body.generationConfig.responseMimeType = 'application/json';
  const r = await fetch(url, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`AI ${r.status}: ${(await r.text()).slice(0, 300)}`);
  const j = await r.json();
  const cand = (j.candidates || [])[0] || {};
  const text = ((cand.content || {}).parts || []).map((p) => p.text || '').join('').trim().replace(/—/g, ',');
  const sources = (((cand.groundingMetadata || {}).groundingChunks) || [])
    .map((g) => g.web && { title: String(g.web.title || '').slice(0, 120), uri: String(g.web.uri || '') })
    .filter(Boolean).slice(0, 6);
  if (!text && cand.finishReason === 'MAX_TOKENS' && maxTokens < 16000) {
    // The model spent the whole budget thinking; try once more with room to answer.
    return geminiCore(prompt, { search, temperature, maxTokens: Math.min(maxTokens * 4, 32000), json });
  }
  if (!text) throw new Error(`empty AI reply (${cand.finishReason || 'no reason'})`);
  return { text, sources };
}

const bizInfo = (u) => ({
  biz: String(u.seoBusiness || u.name || 'our business').slice(0, 100),
  area: String(u.seoArea || '').slice(0, 120),
  type: String(u.businessType || (u.seoData && u.seoData.kind) || 'local business').slice(0, 60),
});

// ---------------------------------------------------------------------------
// AI writer for review replies, customer offers and review requests.
// POST { uid, mode: 'reviewReply'|'offer'|'reviewAsk', rating, author, text, idea }
functions.http('aiWrite', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`aiw_${x.c.uid}`, 60))) return res.status(429).json({ error: 'Daily limit reached. Try tomorrow.' });
  const { biz, area, type } = bizInfo(x.u);
  const b = x.b;
  const clean = (v, n) => String(v || '').trim().slice(0, n);
  let prompt;
  if (b.mode === 'reviewReply') {
    const rating = Math.max(1, Math.min(5, Number(b.rating) || 5));
    prompt = `You reply to Google reviews for ${biz}, a ${type}${area ? ` in ${area}` : ''}.\n` +
      `Review by ${clean(b.author, 60) || 'a customer'} (${rating} stars): "${clean(b.text, 1500) || '(no text)'}"\n` +
      'Write the owner\'s reply. Rules: 30-70 words, warm, personal, use their first name, mention one detail from the review, ' +
      (rating <= 3
        ? 'apologise sincerely without arguing, do not admit legal fault, invite them to contact us directly to put it right, '
        : 'thank them and invite them back, ') +
      'no em dashes, no emojis, no hashtags, do not offer discounts or refunds unless the review asks. Reply with the text only.';
  } else if (b.mode === 'offer') {
    const idea = clean(b.idea, 300);
    if (idea.length < 3) return res.status(400).json({ error: 'Describe the offer first.' });
    prompt = `Write a short WhatsApp or text message from ${biz}, a ${type}${area ? ` in ${area}` : ''}, to customers who joined its list.\n` +
      `Offer: ${idea}\nRules: under 45 words, friendly, start with "Hi {name},", say the offer and how to claim it, at most 1 emoji, ` +
      'no hashtags, no em dashes, do not invent prices, dates or conditions that are not in the offer, end with "Reply STOP to opt out." Reply with the message only.';
  } else if (b.mode === 'reviewAsk') {
    prompt = `Write a short text message from ${biz}, a ${type}, asking a customer for a Google review.\n` +
      'Rules: under 35 words, start with "Hi {name},", thank them for visiting, ask for a quick review, put {link} where the review link goes, ' +
      'no emojis, no em dashes, no incentives. Reply with the message only.';
  } else return res.status(400).json({ error: 'Bad request.' });
  try {
    const { text } = await gemini(prompt);
    return res.json({ text });
  } catch (e) {
    console.error('aiWrite failed', e.message);
    return res.status(500).json({ error: 'Could not write it right now. Please try again.' });
  }
});

// ---------------------------------------------------------------------------
// AI search check: does Gemini with Google Search recommend this business?
// POST { uid }  -> saves users/{uid}.aiVisibility
// ---------------------------------------------------------------------------
// AI PR: find local media (papers, blogs, food writers, podcasts, guides) that
// AI tools and people read, draft pitches, and watch for new mentions.
function jsonList(text) {
  const m = String(text || '').match(/\[[\s\S]*\]/);
  try { const v = JSON.parse(m ? m[0] : '[]'); return Array.isArray(v) ? v : []; } catch (_) { return []; }
}
const cleanUrl = (u) => { const s = String(u || '').trim(); return /^https?:\/\/[^\s]+$/.test(s) ? s.slice(0, 300) : ''; };

function aiCitedSites(u) {
  const count = {};
  for (const r of (((u.aiVisibility || {}).results) || [])) {
    for (const s of (r.sources || [])) {
      const d = String(s.title || '').toLowerCase().replace(/^www\./, '').trim();
      if (d && d.includes('.')) count[d] = (count[d] || 0) + 1;
    }
  }
  return Object.entries(count).sort((a, b) => b[1] - a[1]).slice(0, 15).map(([site, n]) => ({ site, n }));
}

async function prFindFor(ref, u) {
  const { biz, area, type } = bizInfo(u);
  if (!area) throw new Error('no area');
  const cited = aiCitedSites(u).map((x) => x.site);
  const prompt = [
    `Find up to 15 real media outlets and writers that cover ${type}s in ${area}` + (u.seoCountry ? ` (country code ${region(u.seoCountry)})` : '') + '.',
    'Include local newspapers and news sites, food or lifestyle blogs and magazines, "best of" guide sites, local podcasts and social creators who review places.',
    cited.length ? `AI search tools already quote these sites for this area, include them if they publish reviews or guides: ${cited.join(', ')}.` : '',
    'Only outlets that really exist. For each give: name, type (newspaper, blog, magazine, guide, podcast, creator, directory), url (homepage), contactUrl (their contact, tips or submit page if known, else the homepage), why (one short line on why they fit), aiCited (true if it is one of the AI-quoted sites).',
    'Do not include personal email addresses or phone numbers.',
    'Reply with only a JSON array of objects.',
  ].filter(Boolean).join('\n');
  const r = await gemini(prompt, { search: true, temperature: 0.2 });
  const list = jsonList(r.text).slice(0, 15).map((o) => ({
    name: String(o.name || '').slice(0, 100), type: String(o.type || 'blog').toLowerCase().slice(0, 20),
    url: cleanUrl(o.url), contactUrl: cleanUrl(o.contactUrl) || cleanUrl(o.url),
    why: String(o.why || '').slice(0, 200), aiCited: o.aiCited === true,
  })).filter((o) => o.name && o.url);
  const col = ref.collection('prList');
  const have = new Set((await col.get()).docs.map((d) => String(d.get('url') || '').replace(/\/+$/, '').toLowerCase()));
  let added = 0;
  for (const o of list) {
    const key = o.url.replace(/\/+$/, '').toLowerCase();
    if (have.has(key)) continue;
    have.add(key);
    await col.add({ ...o, status: 'new', by: 'ai', at: admin.firestore.FieldValue.serverTimestamp() });
    added++;
  }
  await logActivity(ref, `AI PR: found ${list.length} media outlets (${added} new) for the media list.`);
  return { found: list.length, added };
}

async function prMonitorFor(ref, u) {
  const { biz, area } = bizInfo(u);
  if (!biz) return [];
  const prompt = `Find news articles, blog posts, guides and lists published in the last 60 days that mention "${biz}"` +
    (area ? ` in ${area}` : '') + '. Only real pages that name this exact business. For each: title, source (site name), url, date (YYYY-MM-DD if known). Reply with only a JSON array; [] if none.';
  const r = await gemini(prompt, { search: true, temperature: 0.1 });
  const found = jsonList(r.text).slice(0, 15).map((o) => ({
    title: String(o.title || '').slice(0, 200), source: String(o.source || '').slice(0, 80),
    url: cleanUrl(o.url), date: String(o.date || '').slice(0, 10),
  })).filter((o) => o.title && o.url);
  const old = (((u.prData || {}).mentions) || []);
  const oldUrls = new Set(old.map((m) => m.url));
  const fresh = found.filter((m) => !oldUrls.has(m.url));
  const mentions = [...fresh.map((m) => ({ ...m, isNew: true })), ...old.map((m) => ({ ...m, isNew: false }))].slice(0, 40);
  await ref.set({ prData: { mentions, checkedAt: admin.firestore.FieldValue.serverTimestamp(), cited: aiCitedSites(u) } }, { merge: true });
  if (fresh.length) await logActivity(ref, `Media monitoring: ${fresh.length} new mention${fresh.length > 1 ? 's' : ''} found.`);
  return fresh;
}

functions.http('prFind', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (planBlock(res, x, 'aiPr')) return;
  if (!(await underLimit(`prf_${x.ref.id}`, 5))) return res.status(429).json({ error: 'You can do this 5 times a day. Please try tomorrow.' });
  try {
    const out = await prFindFor(x.ref, x.u);
    try { await prMonitorFor(x.ref, x.u); } catch (e) { console.error('prMonitor', e.message); }
    return res.json({ ok: true, ...out });
  } catch (e) {
    console.error('prFind', e.message);
    return res.status(e.message === 'no area' ? 400 : 500).json({ error: e.message === 'no area' ? 'Add the business area first.' : 'Could not search right now. Please try again.' });
  }
});

functions.http('prPitch', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (planBlock(res, x, 'aiPr')) return;
  if (!(await underLimit(`prp_${x.ref.id}`, 20))) return res.status(429).json({ error: 'You can do this 20 times a day. Please try tomorrow.' });
  const id = String(x.b.id || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(id)) return res.status(400).json({ error: 'Pick an outlet.' });
  const d = await x.ref.collection('prList').doc(id).get();
  if (!d.exists) return res.status(404).json({ error: 'Not found.' });
  const o = d.data();
  const { biz, area, type } = bizInfo(x.u);
  const angle = String(x.b.angle || '').slice(0, 300);
  const prompt = [
    `Write a short, friendly pitch email from the owner of ${biz}, a ${type} in ${area}, to ${o.name} (${o.type}${o.why ? `: ${o.why}` : ''}).`,
    angle ? `Story angle the owner wants: ${angle}.` : 'Pick one honest, newsworthy angle (history, a signature dish or product, a local story, an event or offer). Do not invent facts, awards or numbers.',
    'Offer a visit, tasting or interview. 120 to 170 words. Plain English, no hype words, no emojis.',
    'Format: first line "Subject: ...", then a blank line, then the email body. End with "[Your name]" and "[Your phone]" placeholders.',
  ].join('\n');
  try {
    const r = await gemini(prompt, { temperature: 0.6 });
    const pitch = String(r.text || '').trim().slice(0, 3000);
    await d.ref.update({ pitch, status: o.status === 'new' ? 'drafted' : o.status, pitchAt: admin.firestore.FieldValue.serverTimestamp() });
    return res.json({ pitch });
  } catch (e) {
    console.error('prPitch', e.message);
    return res.status(500).json({ error: 'Could not write the pitch right now.' });
  }
});

async function runAiVisibility(ref, u, by = 'system') {
  const { biz, area, type } = bizInfo(u);
  if (!area) throw new Error('no area');
  const t = type.toLowerCase();
  const where = u.seoCountry ? `${area} (country code ${region(u.seoCountry)})` : area;
  const qs0 = [`What are the best ${t}s in ${area}?`, `Recommend a good ${t} near ${area}.`, `Where should I go for a ${t} in ${area}? Give me your top picks.`];
  const qs = qs0.map((q) => q.replace(area, where));
  const key = biz.toLowerCase().replace(/[^a-z0-9 ]/g, '').split(' ').filter((w) => w.length > 2 && !['the', 'and', 'ltd', 'limited'].includes(w));
  const mentioned = (s2) => {
    const low = s2.toLowerCase();
    if (low.includes(biz.toLowerCase())) return true;
    return key.length > 0 && key.every((w) => low.includes(w));
  };
  const results = [];
  for (const q of qs) {
    const r = await gemini(`${q} Answer in a short list of up to 8 places with one line each.`, { search: true, temperature: 0.2 });
    const m = mentioned(r.text);
    const line = r.text.split('\n').find((l) => mentioned(l)) || '';
    results.push({ q, mentioned: m, line: line.slice(0, 300), answer: r.text.slice(0, 1500), sources: r.sources });
  }
  const score = Math.round((100 * results.filter((r) => r.mentioned).length) / results.length);
  const tips = [];
  if (score < 100) {
    tips.push('Get more Google reviews that mention what you do and your area (for example "best curry in St John\'s Wood").');
    tips.push('Make sure your website says your business type, area, opening hours and menu or services in plain text.');
    tips.push('Get listed on local "best of" lists, food blogs and directories that AI tools read (see Listings).');
    tips.push('Keep the same name, address and phone everywhere.');
  }
  await ref.set({ aiVisibility: { at: admin.firestore.FieldValue.serverTimestamp(), score, results, tips } }, { merge: true });
  await logActivity(ref, `AI search check: recommended in ${results.filter((r) => r.mentioned).length} of ${results.length} answers.`, by);
  return score;
}

functions.http('aiVisibility', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (planBlock(res, x, 'aiSearch')) return;
  if (!(await underLimit(`aiv_${x.ref.id}`, 3))) return res.status(429).json({ error: 'You can run this 3 times a day. Please try tomorrow.' });
  if (!bizInfo(x.u).area) return res.status(400).json({ error: 'Add the business area in Local SEO first.' });
  try {
    const score = await runAiVisibility(x.ref, x.u, x.c.email);
    return res.json({ ok: true, score });
  } catch (e) {
    console.error('aiVisibility failed', e.message);
    return res.status(500).json({ error: 'The AI check failed. Please try again in a few minutes.' });
  }
});

// ---------------------------------------------------------------------------
// Public join page: customers opt in to a business's offers list.
// GET  ?c=<uid>                         -> { name }
// POST { c, name, phone, email, birthday, consent, ref } -> { code }
functions.http('joinList', async (req, res) => {
  aiUid = null;
  if (cors(req, res, 'GET, POST, OPTIONS', true)) return res.status(204).send('');
  const ip = (req.get('x-forwarded-for') || req.ip || 'x').split(',')[0].trim();
  const cid = String((req.method === 'GET' ? req.query.c : (req.body || {}).c) || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(cid)) return res.status(400).json({ error: 'This link is not valid.' });
  const ref = db.collection('users').doc(cid);
  const snap = await ref.get();
  if (!snap.exists || snap.get('paused') === true) return res.status(404).json({ error: 'This link is not active.' });
  const name = String(snap.get('seoBusiness') || snap.get('name') || 'our business').slice(0, 100);
  if (req.method === 'GET') return res.json({ name });
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const b = req.body || {};
  const clean = (v, n) => String(v || '').trim().slice(0, n);
  const cust = {
    name: clean(b.name, 80),
    phone: clean(b.phone, 30).replace(/[^0-9+ ]/g, ''),
    email: clean(b.email, 200).toLowerCase(),
    birthday: /^\d{2}-\d{2}$/.test(String(b.birthday || '')) ? String(b.birthday) : '',
  };
  if (!cust.name) return res.status(400).json({ error: 'Add your name.' });
  if (!cust.phone && !cust.email) return res.status(400).json({ error: 'Add a mobile number or email.' });
  if (b.consent !== true) return res.status(400).json({ error: 'Please tick the box to agree to receive offers.' });
  if (!(await underLimit(`join_${ip}`, 10))) return res.status(429).json({ error: 'Too many sign-ups today.' });
  const col = ref.collection('customers');
  const key = cust.phone || cust.email;
  const dup = await col.where('key', '==', key).limit(1).get();
  if (!dup.empty) return res.json({ code: dup.docs[0].get('code'), name, again: true });
  const code = Math.random().toString(36).slice(2, 8).toUpperCase();
  let referredBy = '';
  const rc = clean(b.ref, 10).toUpperCase();
  if (/^[A-Z0-9]{6}$/.test(rc)) {
    const r = await col.where('code', '==', rc).limit(1).get();
    if (!r.empty) {
      referredBy = rc;
      await r.docs[0].ref.update({ referrals: admin.firestore.FieldValue.increment(1) });
    }
  }
  await col.add({
    ...cust, key, code, referredBy, referrals: 0, consent: true, source: 'join page',
    at: admin.firestore.FieldValue.serverTimestamp(),
  });
  await logActivity(ref, `New customer joined the offers list: ${cust.name}${referredBy ? ' (referred by a friend)' : ''}.`);
  return res.json({ code, name });
});


// ---------------------------------------------------------------------------
// AI Profile Editor: suggests improvements to the Google Business Profile.
// POST { uid, locked: [fields] } -> saves users/{uid}.aiProfile
// (Suggest-and-copy for now; pushing to Google needs Business Profile API access.)
async function runAiProfile(ref, u, locked = [], by = 'system') {
  const { biz, area, type } = bizInfo(u);
  const d = u.seoData || {};
  const comps = (d.competitors || []).filter((c) => !c.you).slice(0, 5).map((c) => c.name).join(', ');
  const prompt = `You improve Google Business Profiles for local businesses.\n` +
    `Business: ${biz}\nType: ${type}\nGoogle category now: ${d.kind || 'unknown'}\nArea: ${area || d.address || 'unknown'}\n` +
    `Country code: ${u.seoCountry || 'GB'}\nCurrent description: ${d.about || '(none)'}\n` +
    `Opening hours: ${(d.hours || []).join('; ') || '(none)'}\nWebsite: ${d.website || '(none)'}\n` +
    `Rating ${d.rating || '-'} from ${d.reviews || 0} reviews. Searches we track: ${(d.keywords || []).join(', ')}.\n` +
    `Top local competitors: ${comps || 'unknown'}.\n` +
    `Fields the owner locked (do not suggest changes for them): ${locked.join(', ') || 'none'}.\n\n` +
    'Reply with JSON only, in this shape:\n' +
    '{"description": "new description, 500-740 characters, natural, mentions main products or services, the area and what makes it different, no prices, no phone numbers, no links, no ALL CAPS, no em dashes",\n' +
    ' "primaryCategory": "best Google primary category name",\n' +
    ' "extraCategories": ["up to 5 relevant extra Google category names"],\n' +
    ' "services": [{"name": "service or menu highlight", "description": "under 250 characters"}],\n' +
    ' "attributes": ["up to 8 Google attributes worth turning on if true, e.g. Offers delivery, Wheelchair-accessible entrance"],\n' +
    ' "photoIdeas": ["6 short photo ideas to upload this month"],\n' +
    ' "fixes": ["up to 5 short, specific fixes for gaps you can see, e.g. add holiday hours, add a booking link"]}\n' +
    'Give 4-8 services. Use the language of the country. Do not invent awards, prices or facts that are not given; keep claims general if unsure.';
  const r = await gemini(prompt, { json: true, temperature: 0.6, maxTokens: 4096 });
  let j;
  try { j = JSON.parse(r.text.replace(/^```json\s*|```$/g, '')); } catch (_) { throw new Error('bad json'); }
  const str = (v, n) => String(v || '').replace(/—/g, ',').slice(0, n);
  const list = (v, n, m) => (Array.isArray(v) ? v : []).slice(0, n).map((e) => str(e, m)).filter(Boolean);
  const out = {
    at: admin.firestore.FieldValue.serverTimestamp(),
    description: locked.includes('description') ? '' : str(j.description, 750),
    primaryCategory: locked.includes('categories') ? '' : str(j.primaryCategory, 80),
    extraCategories: locked.includes('categories') ? [] : list(j.extraCategories, 5, 80),
    services: locked.includes('services') ? [] : (Array.isArray(j.services) ? j.services : []).slice(0, 8)
      .map((s2) => ({ name: str(s2 && s2.name, 80), description: str(s2 && s2.description, 300) })).filter((s2) => s2.name),
    attributes: locked.includes('attributes') ? [] : list(j.attributes, 8, 80),
    photoIdeas: locked.includes('photos') ? [] : list(j.photoIdeas, 6, 120),
    fixes: list(j.fixes, 5, 200),
  };
  await ref.set({ aiProfile: out }, { merge: true });
  await logActivity(ref, 'AI profile suggestions made.', by);
}

functions.http('aiProfile', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`aip_${x.ref.id}`, 10))) return res.status(429).json({ error: 'You can do this 10 times a day. Please try tomorrow.' });
  const locked = Array.isArray(x.b.locked) ? x.b.locked.map(String).slice(0, 10) : [];
  try {
    await runAiProfile(x.ref, x.u, locked, x.c.email);
    return res.json({ ok: true });
  } catch (e) {
    console.error('aiProfile failed', e.message);
    return res.status(500).json({ error: 'Could not make suggestions right now. Please try again.' });
  }
});


// ---------------------------------------------------------------------------
// Daily morning update for every client, written into their Messages.
// Private: Cloud Scheduler calls it every morning.
const DAILY_TIPS = [
  'Reply to every Google review within 24 hours. Google notices.',
  'Add 2 or 3 new photos to your Google profile this week.',
  'Ask your happiest customer today for a Google review. Use Reviews in the app.',
  'Check your opening hours are right for the next bank holiday or festival.',
  'Share your join link or QR code so more customers get your offers.',
  'A short video of your work or food gets far more views than a photo.',
  'Make sure your website, Facebook and Google all show the same phone number.',
  'Thank a customer by name in your next post. People love it.',
  'Reward customers who bring friends. See Top referrers in My Customers.',
  'Look at Competitors to see who is above you on the map, and why.',
];

async function digestFor(doc) {
  const u = doc.data();
  const ref = doc.ref;
  const notify = await ref.collection('settings').doc('notify').get();
  if (notify.exists && notify.get('daily') === false) return false;
  const d = u.seoData || {};
  const prev = u.digestState || {};
  const since = prev.at && prev.at.toDate ? prev.at.toDate() : new Date(Date.now() - 86400000);
  const today = new Date().toISOString().slice(0, 10);
  const name = String(u.name || u.seoBusiness || '').split(' ')[0] || 'there';
  const lines = [`Good morning ${name}! Here is your update for today.`];

  if (d.rating) {
    const diff = typeof prev.reviews === 'number' ? (d.reviews || 0) - prev.reviews : 0;
    lines.push(`⭐ Google: ${d.rating} stars from ${d.reviews || 0} reviews${diff > 0 ? ` (${diff} new)` : ''}.`);
  }
  if (typeof d.mapScore === 'number') lines.push(`📍 Map visibility: ${d.mapScore}/100.`);
  for (const a of (u.seoAlerts || []).filter((x) => /star review/.test(x)).slice(0, 2)) lines.push(`⚠️ ${a}`);

  const posts = await ref.collection('posts').where('date', '>=', today).orderBy('date').limit(20).get();
  const todayPosts = posts.docs.filter((p) => p.get('date') === today);
  const waiting = posts.docs.filter((p) => p.get('status') === 'review');
  const chName = { google: 'Google', facebook: 'Facebook', instagram: 'Instagram', tiktok: 'TikTok', linkedin: 'LinkedIn' };
  const whenOf = (p) => {
    const t = String(p.get('time') || '');
    const ch = (p.get('channels') || []).map((c) => chName[c] || c).join(', ');
    return `${t ? ` at ${t}` : ''}${ch ? ` on ${ch}` : ''}`;
  };
  if (todayPosts.length) lines.push(`📅 Posting today: ${todayPosts.map((p) => `${String(p.get('topic') || '').slice(0, 60)}${whenOf(p)}`).join('; ')}.`);
  const next = posts.docs.find((p) => p.get('date') > today && p.get('status') !== 'draft');
  if (next) {
    const nd = new Date(`${next.get('date')}T12:00:00Z`).toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' });
    lines.push(`🗓️ Next post: ${nd}${whenOf(next)}: ${String(next.get('topic') || '').slice(0, 60)}.`);
  }
  if (waiting.length) lines.push(`✅ ${waiting.length} post${waiting.length > 1 ? 's' : ''} waiting for your OK in Content Calendar.`);
  else if (posts.empty) lines.push('📅 No posts planned yet. Open Content Calendar and tap the AI plan.');

  const yday = new Date(Date.now() - 86400000).toISOString().slice(0, 10);
  const od = await ref.collection('orderDays').where('date', '==', yday).get();
  if (!od.empty) {
    let o = 0, sales = 0;
    od.forEach((x) => { o += x.get('orders') || 0; sales += x.get('sales') || 0; });
    const cur = { GB: '£', IN: '₹', US: '$', AU: '$', CA: '$', IE: '€', AE: 'AED ' }[u.seoCountry || 'GB'] || '';
    lines.push(`🛵 Online orders yesterday: ${o} orders, ${cur}${sales.toFixed(2)}.`);
  }
  const photos = await ref.collection('photos').limit(15).get();
  if (photos.size < 15) lines.push(`📷 Add ${15 - photos.size} more photo${15 - photos.size > 1 ? 's' : ''} to your photo library so posts can go out with pictures.`);
  const joined = await ref.collection('customers').where('at', '>', since).limit(50).get();
  if (!joined.empty) lines.push(`🎉 ${joined.size} new customer${joined.size > 1 ? 's' : ''} joined your offers list.`);

  const day = Math.floor(Date.now() / 86400000);
  lines.push(`💡 Tip: ${DAILY_TIPS[day % DAILY_TIPS.length]}`);

  await ref.collection('messages').add({
    text: lines.join('\n').slice(0, 2000), by: 'auto', byName: 'Meghna Marketing',
    fromTeam: true, auto: true, daily: true, at: admin.firestore.FieldValue.serverTimestamp(),
  });
  await ref.set({ digestState: { at: admin.firestore.FieldValue.serverTimestamp(), reviews: d.reviews || 0 } }, { merge: true });
  return true;
}


// ---------------------------------------------------------------------------
// Client list helper for scheduled jobs: real clients only.
function isClientDoc(u) {
  return (u.seoBusiness || (Array.isArray(u.services) && u.services.length)) &&
    String(u.email || '').toLowerCase() !== OWNER && u.paused !== true && !u.managed;
}

// ---------------------------------------------------------------------------
// Weekly AI action plan: the 3 most useful things to do this week.
async function makeActionPlan(ref, u) {
  const d = u.seoData || {};
  const [posts, photos, cust, orders] = await Promise.all([
    ref.collection('posts').where('date', '>=', new Date().toISOString().slice(0, 10)).limit(30).get(),
    ref.collection('photos').limit(40).get(),
    ref.collection('customers').limit(500).get(),
    ref.collection('orderDays').orderBy('date', 'desc').limit(28).get(),
  ]);
  const low = (d.latestReviews || []).filter((r) => r.rating && r.rating <= 3).length;
  let sales = 0;
  orders.forEach((o) => { sales += o.get('sales') || 0; });
  const { biz, area, type } = bizInfo(u);
  const facts = [
    `Business: ${biz}, a ${type}${area ? ` in ${area}` : ''}.`,
    `Google: ${d.rating || '-'} stars, ${d.reviews || 0} reviews, ${low} of the latest 5 reviews are 3 stars or less.`,
    `Map visibility ${d.mapScore ?? '-'}/100, top-3 in ${d.top3 ?? '-'} of ${d.total ?? '-'} map spots. Profile score ${d.profileScore ?? '-'}/100.`,
    `Has description: ${d.about ? 'yes' : 'no'}; opening hours: ${(d.hours || []).length ? 'yes' : 'no'}; website: ${d.website ? 'yes' : 'no'}.`,
    `Top competitors: ${(d.competitors || []).filter((c) => !c.you).slice(0, 3).map((c) => `${c.name} (${c.rating || '-'}★, ${c.reviews || 0} reviews)`).join('; ') || 'unknown'}.`,
    `Upcoming planned posts: ${posts.size}. Photo library: ${photos.size} photos. Customers on offers list: ${cust.size}.`,
    `Online order days recorded in the last 4 weeks: ${orders.size}, sales total ${sales.toFixed(0)}.`,
    `Alerts: ${(u.seoAlerts || []).slice(0, 3).join(' | ') || 'none'}.`,
  ].join('\n');
  const prompt = 'You are a local marketing expert. From these facts, choose the 3 actions that will bring this business the most customers this week.\n' +
    facts + '\n\nReply with JSON only: {"items":[{"title":"short action","why":"one sentence why it matters, using the facts","how":"one or two concrete steps, mentioning the app screen to use if relevant: Reviews, My Customers, Content Calendar, Photo library, Profile Editor, Listings, Seasonal Campaigns, Online Orders"}]}\n' +
    'Be specific and practical. No em dashes. Do not invent numbers.';
  const r = await gemini(prompt, { json: true, temperature: 0.4, maxTokens: 2048 });
  const j = JSON.parse(r.text.replace(/^```json\s*|```$/g, ''));
  const items = (Array.isArray(j.items) ? j.items : []).slice(0, 3).map((x) => ({
    title: String(x.title || '').slice(0, 120), why: String(x.why || '').slice(0, 300), how: String(x.how || '').slice(0, 400),
  })).filter((x) => x.title);
  if (!items.length) throw new Error('no plan');
  await ref.set({ actionPlan: { at: admin.firestore.FieldValue.serverTimestamp(), items } }, { merge: true });
  return items;
}

functions.http('actionPlanNow', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`apn_${x.ref.id}`, 5))) return res.status(429).json({ error: 'You can do this 5 times a day.' });
  try {
    await makeActionPlan(x.ref, x.u);
    return res.json({ ok: true });
  } catch (e) {
    console.error('actionPlanNow', e.message);
    return res.status(500).json({ error: 'Could not make the plan right now. Please try again.' });
  }
});


// ---------------------------------------------------------------------------
// Monthly report: on the 1st, a summary of last month for every client,
// saved to the client and sent in Messages.
async function monthSummary(ref, u, month) {
  const start = `${month}-01`;
  const endD = new Date(Date.UTC(Number(month.slice(0, 4)), Number(month.slice(5, 7)), 1));
  const end = endD.toISOString().slice(0, 10);
  const [hist, posts, cust, orders, fb, clicks, till] = await Promise.all([
    ref.collection('seoHistory').orderBy('at').get(),
    ref.collection('posts').where('date', '>=', start).where('date', '<', end).get(),
    ref.collection('customers').where('at', '>=', new Date(`${start}T00:00:00Z`)).where('at', '<', endD).get(),
    ref.collection('orderDays').where('date', '>=', start).where('date', '<', end).get(),
    ref.collection('feedback').where('at', '>=', new Date(`${start}T00:00:00Z`)).where('at', '<', endD).get(),
    ref.collection('linkDays').where('date', '>=', start).where('date', '<', end).get(),
    ref.collection('salesDays').where('date', '>=', start).where('date', '<', end).get(),
  ]);
  const adDoc = await ref.collection('adSpend').doc(month).get().catch(() => null);
  const adSpend = (adDoc && adDoc.exists && Number(adDoc.get('spend'))) || 0;
  let linkClicks = 0, tillSales = 0, tillPayments = 0, tillCurrency = '';
  clicks.forEach((x) => { linkClicks += x.get('total') || 0; });
  till.forEach((x) => { tillSales += x.get('sales') || 0; tillPayments += x.get('orders') || 0; tillCurrency = tillCurrency || x.get('currency') || ''; });
  const inMonth = hist.docs.map((h) => h.data()).filter((h) => h.at && h.at.toDate() >= new Date(`${start}T00:00:00Z`) && h.at.toDate() < endD);
  const first = inMonth[0], last = inMonth[inMonth.length - 1];
  let o = 0, s = 0;
  orders.forEach((x) => { o += x.get('orders') || 0; s += x.get('sales') || 0; });
  const scores = fb.docs.map((f) => f.get('score')).filter((n) => typeof n === 'number');
  const nps = scores.length ? Math.round(100 * (scores.filter((n) => n >= 9).length - scores.filter((n) => n <= 6).length) / scores.length) : null;
  return {
    month,
    rating: last ? last.rating : (u.seoData || {}).rating || null,
    reviewsGained: first && last ? (last.reviews || 0) - (first.reviews || 0) : null,
    mapScore: last ? last.mapScore : null,
    mapChange: first && last ? (last.mapScore || 0) - (first.mapScore || 0) : null,
    posts: posts.docs.filter((p) => ['approved', 'posted'].includes(p.get('status'))).length,
    published: posts.docs.filter((p) => p.get('status') === 'posted').length,
    newCustomers: cust.size,
    orders: o, sales: Math.round(s * 100) / 100,
    nps, feedback: scores.length,
    linkClicks, tillSales: Math.round(tillSales * 100) / 100, tillPayments, tillCurrency,
    adSpend,
    roas: adSpend > 0 ? Math.round(((s + tillSales) / adSpend) * 10) / 10 : null,
    costPerOrder: adSpend > 0 && (o + tillPayments) > 0 ? Math.round((adSpend / (o + tillPayments)) * 100) / 100 : null,
  };
}


// ---------------------------------------------------------------------------
// Website review widget: public, read-only summary of Google reviews (4-5 stars).
functions.http('reviewsWidget', async (req, res) => {
  aiUid = null;
  if (cors(req, res, 'GET, OPTIONS', true)) return res.status(204).send('');
  const cid = String(req.query.c || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(cid)) return res.status(400).json({ error: 'bad id' });
  const snap = await db.collection('users').doc(cid).get();
  if (!snap.exists || snap.get('paused') === true) return res.status(404).json({ error: 'not found' });
  const u = snap.data();
  const d = u.seoData || {};
  res.set('Cache-Control', 'public, max-age=3600');
  return res.json({
    name: String(u.seoBusiness || u.name || ''),
    rating: d.rating || null,
    reviews: d.reviews || 0,
    link: d.reviewLink || (d.placeId ? `https://search.google.com/local/writereview?placeid=${d.placeId}` : ''),
    maps: d.placeId ? `https://www.google.com/maps/place/?q=place_id:${d.placeId}` : '',
    latest: (d.latestReviews || []).filter((r) => r.rating >= 4 && r.text).slice(0, 5)
      .map((r) => ({ author: r.author, rating: r.rating, text: r.text.slice(0, 400), when: r.when })),
  });
});

// ---------------------------------------------------------------------------
// Customer feedback survey (NPS). Everyone is offered the Google review link;
// low scores also alert the business privately so they can put it right.
functions.http('survey', async (req, res) => {
  aiUid = null;
  if (cors(req, res, 'GET, POST, OPTIONS', true)) return res.status(204).send('');
  const ip = (req.get('x-forwarded-for') || req.ip || 'x').split(',')[0].trim();
  const cid = String((req.method === 'GET' ? req.query.c : (req.body || {}).c) || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(cid)) return res.status(400).json({ error: 'This link is not valid.' });
  const ref = db.collection('users').doc(cid);
  const snap = await ref.get();
  if (!snap.exists || snap.get('paused') === true) return res.status(404).json({ error: 'This link is not active.' });
  const u = snap.data();
  const d = u.seoData || {};
  const name = String(u.seoBusiness || u.name || 'our business').slice(0, 100);
  const link = d.reviewLink || (d.placeId ? `https://search.google.com/local/writereview?placeid=${d.placeId}` : '');
  if (req.method === 'GET') return res.json({ name });
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const b = req.body || {};
  const score = Math.round(Number(b.score));
  if (!(score >= 0 && score <= 10)) return res.status(400).json({ error: 'Pick a score from 0 to 10.' });
  if (!(await underLimit(`svy_${ip}`, 10))) return res.status(429).json({ error: 'Too many answers today.' });
  const clean = (v, n) => String(v || '').trim().slice(0, n);
  await ref.collection('feedback').add({
    score, comment: clean(b.comment, 1000), name: clean(b.name, 80), contact: clean(b.contact, 120),
    at: admin.firestore.FieldValue.serverTimestamp(),
  });
  if (score <= 6) {
    await ref.collection('messages').add({
      text: `⚠️ A customer scored you ${score}/10${b.comment ? `: "${clean(b.comment, 300)}"` : ''}. ${b.contact ? `They left contact details (${clean(b.contact, 120)}), so you can reach out and put it right.` : 'See Customer Feedback.'}`,
      by: 'auto', byName: 'Meghna Marketing', fromTeam: true, auto: true, at: admin.firestore.FieldValue.serverTimestamp(),
    });
  }
  return res.json({ ok: true, name, link });
});

// ---------------------------------------------------------------------------
// Proposals with e-sign. The team creates /proposals/{id} in the app; the
// business opens a public link to read and accept it.
functions.http('proposal', async (req, res) => {
  aiUid = null;
  if (cors(req, res, 'GET, POST, OPTIONS', true)) return res.status(204).send('');
  const pid = String((req.method === 'GET' ? req.query.p : (req.body || {}).p) || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(pid)) return res.status(400).json({ error: 'This link is not valid.' });
  const ref = db.collection('proposals').doc(pid);
  const snap = await ref.get();
  if (!snap.exists) return res.status(404).json({ error: 'Proposal not found.' });
  const p = snap.data();
  const pub = {
    business: p.business, contactName: p.contactName || '', plan: p.plan, price: p.price, currency: p.currency || '£',
    services: p.services || [], notes: p.notes || '', terms: p.terms || '', status: p.status,
    acceptedName: p.acceptedName || '', acceptedAt: p.acceptedAt ? p.acceptedAt.toDate().toISOString() : '',
    createdAt: p.createdAt ? p.createdAt.toDate().toISOString() : '',
  };
  if (req.method === 'GET') return res.json(pub);
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  if (p.status === 'accepted') return res.json({ ...pub, already: true });
  const b = req.body || {};
  const signer = String(b.name || '').trim().slice(0, 80);
  if (signer.length < 3) return res.status(400).json({ error: 'Type your full name to sign.' });
  if (b.agree !== true) return res.status(400).json({ error: 'Tick the box to agree.' });
  const ip = (req.get('x-forwarded-for') || req.ip || '').split(',')[0].trim();
  await ref.update({
    status: 'accepted', acceptedName: signer, acceptedIp: ip.slice(0, 60),
    acceptedAgent: String(req.get('user-agent') || '').slice(0, 200),
    acceptedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  return res.json({ ...pub, status: 'accepted', acceptedName: signer, acceptedAt: new Date().toISOString() });
});

// ---------------------------------------------------------------------------
// Google Search Console: searches, clicks and top search words for the
// client's website, using the access they gave with "Connect Google".
async function gscFor(ref, u) {
  const sec = await db.collection('secure').doc(ref.id).get();
  const rt = sec.exists ? sec.get('googleRefreshToken') : '';
  if (!rt) throw new Error('not connected');
  const at = await googleAccess(rt);
  const sites = ((await gget('https://www.googleapis.com/webmasters/v3/sites', at)).siteEntry || [])
    .filter((s) => s.permissionLevel !== 'siteUnverifiedUser');
  if (!sites.length) throw new Error('no Search Console site');
  let host = '';
  try { host = new URL(String((u.seoData || {}).website || '')).hostname.replace(/^www\./, ''); } catch (_) {}
  const norm = (s) => s.siteUrl.replace(/^sc-domain:/, '').replace(/^https?:\/\//, '').replace(/^www\./, '').replace(/\/.*$/, '');
  const matching = host ? sites.filter((s) => norm(s) === host) : [];
  const day = (n) => new Date(Date.now() - n * 86400000).toISOString().slice(0, 10);
  const query = async (siteUrl, body) => {
    const r = await fetch(`https://www.googleapis.com/webmasters/v3/sites/${encodeURIComponent(siteUrl)}/searchAnalytics/query`, {
      method: 'POST', headers: { Authorization: `Bearer ${at}`, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    });
    if (!r.ok) throw new Error(`gsc ${r.status} ${(await r.text()).slice(0, 200)}`);
    return (await r.json()).rows || [];
  };
  // Several properties can cover one website (www, non-www, domain): use the one with the most data.
  const cands = (matching.length ? matching : sites).slice(0, 6);
  let pick = cands[0], best = -1;
  for (const s of cands) {
    try {
      const rows = await query(s.siteUrl, { startDate: day(30), endDate: day(3) });
      const imp = rows[0] ? rows[0].impressions || 0 : 0;
      if (imp > best) { best = imp; pick = s; }
    } catch (_) {}
  }
  const q = async (body) => {
    const r = await fetch(`https://www.googleapis.com/webmasters/v3/sites/${encodeURIComponent(pick.siteUrl)}/searchAnalytics/query`, {
      method: 'POST', headers: { Authorization: `Bearer ${at}`, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    });
    if (!r.ok) throw new Error(`gsc ${r.status} ${(await r.text()).slice(0, 200)}`);
    return (await r.json()).rows || [];
  };
  // Search Console data is about 3 days behind.
  const [daily, prev, top, histRows, pairs] = await Promise.all([
    q({ startDate: day(30), endDate: day(3), dimensions: ['date'] }),
    q({ startDate: day(58), endDate: day(31) }),
    q({ startDate: day(30), endDate: day(3), dimensions: ['query'], rowLimit: 10 }),
    q({ startDate: day(480), endDate: day(3), dimensions: ['date'], rowLimit: 500 }).catch(() => []),
    q({ startDate: day(30), endDate: day(3), dimensions: ['query', 'page'], rowLimit: 500 }).catch(() => []),
  ]);
  // Daily history (up to 16 months) for the before/after "what our work changed" view.
  const hist = {};
  for (const r of histRows) hist[r.keys[0]] = [r.clicks || 0, r.impressions || 0];
  // Search wins: searches where the site is shown but sits just off the top spots.
  const topCtr = 0.15;
  const wins = pairs
    .filter((r) => (r.position || 99) >= 4 && (r.position || 99) <= 30 && (r.impressions || 0) >= 5)
    .map((r) => ({
      q: String(r.keys[0]).slice(0, 100), page: String(r.keys[1]).slice(0, 200),
      c: r.clicks || 0, i: r.impressions || 0, p: Math.round((r.position || 0) * 10) / 10,
      gain: Math.max(0, Math.round((r.impressions || 0) * topCtr - (r.clicks || 0))),
    }))
    .sort((a, b) => b.gain - a.gain || b.i - a.i)
    .slice(0, 10);
  const sum = (rows, k) => rows.reduce((a, r) => a + (r[k] || 0), 0);
  const clicks = sum(daily, 'clicks'), impressions = sum(daily, 'impressions');
  const pos = impressions ? daily.reduce((a, r) => a + (r.position || 0) * (r.impressions || 0), 0) / impressions : null;
  const data = {
    at: admin.firestore.FieldValue.serverTimestamp(),
    site: pick.siteUrl, from: day(30), to: day(3),
    clicks, impressions, ctr: impressions ? Math.round((clicks / impressions) * 1000) / 10 : 0,
    position: pos ? Math.round(pos * 10) / 10 : null,
    prevClicks: prev[0] ? prev[0].clicks || 0 : 0, prevImpressions: prev[0] ? prev[0].impressions || 0 : 0,
    daily: daily.map((r) => ({ d: r.keys[0], c: r.clicks || 0, i: r.impressions || 0 })),
    topQueries: top.map((r) => ({ q: String(r.keys[0]).slice(0, 100), c: r.clicks || 0, i: r.impressions || 0, p: Math.round((r.position || 0) * 10) / 10 })),
    wins,
  };
  if (Object.keys(hist).length) data.hist = hist;
  // Replace the whole map (old tips stay only if the same searches are still wins).
  const oldTips = ((u.gscData || {}).tips || []).filter((t) => wins.some((w) => w.q === t.q));
  data.tips = oldTips;
  await ref.update({ gscData: data });
  return data;
}

// AI advice for each search win: what to change on the page / profile / posts.
functions.http('searchWinsAi', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  const wins = ((x.u.gscData || {}).wins || []).slice(0, 8);
  if (!wins.length) return res.status(400).json({ error: 'No search wins yet. Refresh the Search Console figures first.' });
  if (!(await underLimit(`wins_${x.ref.id}`, 5))) return res.status(429).json({ error: 'Please try again tomorrow.' });
  const bi = bizInfo(x.u);
  const prompt = `You are a local SEO expert. Business: ${bi.biz}, a ${bi.type}${bi.area ? ` in ${bi.area}` : ''}.
These Google searches show the business's website but it ranks just off the top spots (last 28 days):
${wins.map((w, i) => `${i + 1}. "${w.q}" - position ${w.p}, shown ${w.i} times, ${w.c} clicks, page: ${w.page}`).join('\n')}
For each search, give ONE specific, practical change to move it into the top 3: for example a page title or heading to add,
a short section of text to add to that page, a Google Business Profile change, or a post idea. Use plain, simple English.
Do not invent facts about the business. Reply as JSON: [{"q": "<the search exactly>", "action": "<what to do, max 45 words>", "where": "website|google profile|posts"}]`;
  try {
    const out = await gemini(prompt, { json: true, temperature: 0.4, maxTokens: 4096 });
    let tips = [];
    try { tips = JSON.parse(out.text.replace(/^```json\s*|```$/g, '')); } catch (_) {}
    if (tips && !Array.isArray(tips)) tips = tips.items || tips.tips || Object.values(tips).find(Array.isArray) || [];
    const lc = (s) => String(s || '').toLowerCase().replace(/["']/g, '').trim();
    tips = (Array.isArray(tips) ? tips : [])
      .map((t) => { const w = t && wins.find((x) => lc(x.q) === lc(t.q)); return w ? { ...t, q: w.q } : null; })
      .filter(Boolean)
      .map((t) => ({ q: String(t.q).slice(0, 100), action: String(t.action || '').slice(0, 400), where: String(t.where || '').slice(0, 20) }));
    if (!tips.length) return res.status(500).json({ error: 'The AI did not give usable advice. Please try again.' });
    await x.ref.update({ 'gscData.tips': tips, 'gscData.tipsAt': admin.firestore.FieldValue.serverTimestamp() });
    await logActivity(x.ref, `Search win tips written for ${tips.length} searches.`);
    return res.json({ ok: true, count: tips.length });
  } catch (e) {
    console.error('searchWinsAi', e.message);
    return res.status(500).json({ error: 'Could not write the tips right now. Please try again later.' });
  }
});

// ---------------------------------------------------------------------------
// Google Analytics 4: visitors, where they came from and key actions on the website.
async function ga4For(ref, u) {
  const sec = await db.collection('secure').doc(ref.id).get();
  const rt = sec.exists ? sec.get('googleRefreshToken') : '';
  if (!rt) throw new Error('not connected');
  if (!String(sec.get('googleScopes') || '').includes('analytics.readonly')) throw new Error('reconnect');
  const at = await googleAccess(rt);
  const sums = (await gget('https://analyticsadmin.googleapis.com/v1beta/accountSummaries?pageSize=200', at)).accountSummaries || [];
  const props = [];
  for (const a of sums) for (const p of (a.propertySummaries || [])) props.push({ id: p.property, name: p.displayName || '' });
  if (!props.length) throw new Error('no GA4 property');
  let host = '';
  try { host = new URL(String((u.seoData || {}).website || '')).hostname.replace(/^www\./, ''); } catch (_) {}
  let pick = null;
  for (const p of props.slice(0, 20)) {
    try {
      const streams = (await gget(`https://analyticsadmin.googleapis.com/v1beta/${p.id}/dataStreams`, at)).dataStreams || [];
      const uri = streams.map((s) => (s.webStreamData || {}).defaultUri || '').find(Boolean) || '';
      let h = '';
      try { h = new URL(uri).hostname.replace(/^www\./, ''); } catch (_) {}
      if (host && h === host) { pick = { ...p, uri }; break; }
      if (!pick) pick = { ...p, uri };
    } catch (_) {}
  }
  if (!pick) pick = props[0];
  const run = async (body) => {
    const r = await fetch(`https://analyticsdata.googleapis.com/v1beta/${pick.id}:runReport`, {
      method: 'POST', headers: { Authorization: `Bearer ${at}`, 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    });
    if (!r.ok) throw new Error(`ga4 ${r.status} ${(await r.text()).slice(0, 200)}`);
    return (await r.json()).rows || [];
  };
  const range = [{ startDate: '28daysAgo', endDate: 'yesterday' }];
  const metricsOf = (row) => (row ? row.metricValues.map((m) => Number(m.value) || 0) : [0, 0, 0]);
  const [tot, prevTot, channels, pages, events] = await Promise.all([
    run({ dateRanges: range, metrics: [{ name: 'sessions' }, { name: 'activeUsers' }, { name: 'keyEvents' }] }),
    run({ dateRanges: [{ startDate: '56daysAgo', endDate: '29daysAgo' }], metrics: [{ name: 'sessions' }, { name: 'activeUsers' }, { name: 'keyEvents' }] }),
    run({ dateRanges: range, dimensions: [{ name: 'sessionDefaultChannelGroup' }], metrics: [{ name: 'sessions' }, { name: 'keyEvents' }], limit: 8,
      orderBys: [{ metric: { metricName: 'sessions' }, desc: true }] }),
    run({ dateRanges: range, dimensions: [{ name: 'landingPagePlusQueryString' }], metrics: [{ name: 'sessions' }], limit: 6,
      orderBys: [{ metric: { metricName: 'sessions' }, desc: true }] }),
    run({ dateRanges: range, dimensions: [{ name: 'eventName' }], metrics: [{ name: 'keyEvents' }], limit: 8,
      orderBys: [{ metric: { metricName: 'keyEvents' }, desc: true }] }).catch(() => []),
  ]);
  const [sessions, users, keyEvents] = metricsOf(tot[0]);
  const [pSessions, pUsers, pKeyEvents] = metricsOf(prevTot[0]);
  const data = {
    at: admin.firestore.FieldValue.serverTimestamp(),
    property: String(pick.name).slice(0, 100), site: String(pick.uri || '').slice(0, 200),
    sessions, users, keyEvents, prevSessions: pSessions, prevUsers: pUsers, prevKeyEvents: pKeyEvents,
    channels: channels.map((r) => ({ n: String(r.dimensionValues[0].value).slice(0, 40), s: Number(r.metricValues[0].value) || 0, k: Number(r.metricValues[1].value) || 0 })),
    pages: pages.map((r) => ({ p: String(r.dimensionValues[0].value).slice(0, 120), s: Number(r.metricValues[0].value) || 0 })),
    events: events.map((r) => ({ n: String(r.dimensionValues[0].value).slice(0, 60), k: Number(r.metricValues[0].value) || 0 })).filter((e) => e.k > 0),
  };
  await ref.update({ ga4Data: data });
  return data;
}

functions.http('ga4Now', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`ga4_${x.ref.id}`, 10))) return res.status(429).json({ error: 'Please try again tomorrow.' });
  try {
    const d = await ga4For(x.ref, x.u);
    return res.json({ ok: true, sessions: d.sessions });
  } catch (e) {
    const m = e.message || '';
    console.error('ga4Now', m);
    if (m === 'not connected') return res.status(400).json({ error: 'Connect Google first.' });
    if (m === 'reconnect') return res.status(400).json({ error: 'Google needs one more permission for Analytics. Tap "Connect Google" again and allow Analytics.' });
    if (m === 'no GA4 property') return res.status(400).json({ error: 'No Google Analytics property found for this Google account.' });
    if (/ga4 403|analyticsadmin.* 403/.test(m)) return res.status(400).json({ error: 'Google Analytics refused access. Check that this Google account can see the website in Analytics.' });
    return res.status(500).json({ error: 'Could not read Google Analytics right now. Please try again later.' });
  }
});

functions.http('searchConsoleNow', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`gsc_${x.ref.id}`, 10))) return res.status(429).json({ error: 'Please try again tomorrow.' });
  try {
    const d = await gscFor(x.ref, x.u);
    return res.json({ ok: true, clicks: d.clicks });
  } catch (e) {
    const m = e.message || '';
    console.error('searchConsoleNow', m);
    if (m === 'not connected') return res.status(400).json({ error: 'Connect Google first (Connect Accounts).' });
    if (m === 'no Search Console site') return res.status(400).json({ error: 'No website found in Search Console for this Google account. Add the website at search.google.com/search-console first.' });
    return res.status(500).json({ error: 'Could not read Search Console right now. Please try again later.' });
  }
});

// ---------------------------------------------------------------------------
// Post schedules kept in a client's GitHub repo, shown in the app's calendar.
// The GitHub Action proves who it is with GitHub's own signed token (OIDC), so
// no password or key is stored anywhere. Add more repos here for new clients.
// A repo mapped to one uid posts by itself (the app only shows the schedule).
// A repo mapped to '*' holds folders for many clients: it sends a uid with each
// schedule, and the app posts those to the client's Google profile on time.
const GITHUB_SCHEDULE_REPOS = {
  'orbhiker-cell/meghna-marketing': 'dUa485g8USOpFH63tIfHm3yhpVP2', // Meghna Grill
  'orbhiker-cell/meghna-clients': '*', // all other clients
};
let ghJwks = null, ghJwksAt = 0;
async function verifyGithubOidc(token) {
  const [h64, p64, s64] = String(token || '').split('.');
  if (!h64 || !p64 || !s64) throw new Error('bad token');
  const header = JSON.parse(Buffer.from(h64, 'base64url').toString());
  const claims = JSON.parse(Buffer.from(p64, 'base64url').toString());
  if (!ghJwks || Date.now() - ghJwksAt > 3600000) {
    ghJwks = (await (await fetch('https://token.actions.githubusercontent.com/.well-known/jwks')).json()).keys || [];
    ghJwksAt = Date.now();
  }
  const jwk = ghJwks.find((k) => k.kid === header.kid);
  if (!jwk || header.alg !== 'RS256') throw new Error('unknown key');
  const crypto = require('crypto');
  const ok = crypto.verify('RSA-SHA256', Buffer.from(`${h64}.${p64}`), crypto.createPublicKey({ key: jwk, format: 'jwk' }), Buffer.from(s64, 'base64url'));
  if (!ok) throw new Error('bad signature');
  const now = Date.now() / 1000;
  if (claims.iss !== 'https://token.actions.githubusercontent.com') throw new Error('bad issuer');
  if (claims.aud !== 'meghna-app') throw new Error('bad audience');
  if (!(claims.exp > now) || (claims.nbf && claims.nbf > now + 60)) throw new Error('expired');
  return claims;
}

functions.http('syncGithubSchedule', async (req, res) => {
  aiUid = null;
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  let claims;
  try { claims = await verifyGithubOidc(String(req.get('authorization') || '').replace(/^Bearer\s+/i, '')); } catch (e) {
    return res.status(401).json({ error: `Not allowed (${e.message}).` });
  }
  const mapped = GITHUB_SCHEDULE_REPOS[claims.repository];
  if (!mapped || claims.ref !== 'refs/heads/main') return res.status(403).json({ error: 'This repo is not linked to a client.' });
  const multi = mapped === '*';
  const uid = multi ? String((req.body || {}).uid || '') : mapped;
  if (!/^[A-Za-z0-9]{10,40}$/.test(uid)) return res.status(400).json({ error: 'Bad client id.' });
  if (multi && uid === 'dUa485g8USOpFH63tIfHm3yhpVP2') return res.status(400).json({ error: 'Meghna Grill uses its own repo.' });
  const ref = db.collection('users').doc(uid);
  const usnap = await ref.get();
  const cu = usnap.exists ? usnap.data() : {};
  // Clients added by the owner are "managed" (no login of their own) and count too.
  if (!usnap.exists || cu.paused === true || String(cu.email || '').toLowerCase() === OWNER || !(cu.seoBusiness || cu.managed)) {
    return res.status(404).json({ error: 'Client not found (or paused).' });
  }
  const source = multi ? 'repo' : 'github';
  const list = Array.isArray((req.body || {}).posts) ? req.body.posts.slice(0, 200) : [];
  const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Europe/London' });
  const nowHm = new Date().toLocaleTimeString('en-GB', { timeZone: 'Europe/London', hour: '2-digit', minute: '2-digit', hour12: false });
  const bucket = admin.storage().bucket('meghna-marketing.firebasestorage.app');
  const seen = new Set();
  let saved = 0;
  for (const p of list) {
    const folder = String(p.folder || '').replace(/[^A-Za-z0-9_.-]/g, '').slice(0, 120);
    const date = String(p.date || '');
    if (!folder || !/^\d{4}-\d{2}-\d{2}$/.test(date)) continue;
    const time = /^\d\d:\d\d$/.test(String(p.time || '')) ? String(p.time) : '';
    const id = `${multi ? 'rp' : 'gh'}_${folder}`;
    seen.add(id);
    const reel = /reel/i.test(String(p.type || '')) || /reel/i.test(folder);
    const doc = {
      topic: String(p.caption || p.type || 'Post').split('\n')[0].slice(0, 300),
      caption: String(p.caption || '').slice(0, 2200),
      date, time,
      channels: Array.isArray(p.channels) && p.channels.length ? p.channels.map(String).slice(0, 6)
        : (reel ? ['instagram', 'facebook', 'tiktok'] : ['google', 'instagram', 'facebook', 'tiktok']),
      status: date < today || (date === today && time && time <= nowHm) ? 'posted' : 'approved',
      source, createdBy: 'github', updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (multi) {
      // The app posts these itself, so never mark them posted here.
      const cur = await ref.collection('posts').doc(id).get();
      doc.status = cur.exists && cur.get('status') === 'posted' ? 'posted' : 'approved';
      if (!time) doc.time = '12:00';
    }
    // Small preview photo, stored in the app's private storage.
    const thumb = String(p.thumb || '');
    if (/^[A-Za-z0-9+/=]+$/.test(thumb) && thumb.length < 3000000) {
      try {
        const file = bucket.file(`posts/${uid}/${id}.jpg`);
        const tok = require('crypto').randomUUID();
        await file.save(Buffer.from(thumb, 'base64'), { contentType: 'image/jpeg', metadata: { metadata: { firebaseStorageDownloadTokens: tok } } });
        doc.photoUrl = `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/${encodeURIComponent(file.name)}?alt=media&token=${tok}`;
      } catch (e) { console.error('thumb', folder, e.message); }
    }
    await ref.collection('posts').doc(id).set(doc, { merge: true });
    saved++;
  }
  // Posts removed from the GitHub schedule: future ones are deleted, past ones stay as posted.
  const old = await ref.collection('posts').where('source', '==', source).get();
  let removed = 0;
  for (const d of old.docs) {
    if (seen.has(d.id)) continue;
    if ((multi || String(d.get('date')) >= today) && d.get('status') !== 'posted') { await d.ref.delete(); removed++; }
    else if (!multi && d.get('status') !== 'posted') await d.ref.update({ status: 'posted' });
  }
  if (saved || removed) await logActivity(ref, `Post calendar updated from GitHub: ${saved} posts${removed ? `, ${removed} removed` : ''}.`);
  return res.json({ ok: true, saved, removed });
});

// ---------------------------------------------------------------------------
// Scheduled jobs, built for any number of clients ("fan-out"): each scheduled
// starter puts one task per client into a Cloud Tasks queue, and the
// clientTask worker handles that one client. There is no single long loop, so
// there is no client limit, and a failed client is retried on its own.
// WORKER_URL and TASK_SA are set by deploy.sh.
const TASK_QUEUE = 'client-jobs';
const TASK_REGION = 'europe-west2';

// Free trial: 60 days, then the work stops until the owner marks the client paid.
const TRIAL_DAYS = 60;
// Launch switch (owner, in Pricing): until payments are switched on, every
// client has full access, no trial countdown and no plan limits.
let paymentsLive = false;
let launchCheckedAt = 0;
async function refreshLaunch() {
  if (Date.now() - launchCheckedAt < 5 * 60 * 1000) return;
  launchCheckedAt = Date.now();
  try { paymentsLive = ((await db.collection('pricing').doc('launch').get()).data() || {}).payments === true; } catch (e) { console.error('launch flag', e.message); }
}
// What each paid plan includes. During the free trial everything is on.
const PLAN_RANK = { basic: 1, growth: 2, pro: 3 };
const FEATURE_PLAN = {
  social: 'growth', reachMap: 'growth', website: 'growth', aiSearch: 'growth', customers: 'growth', sales: 'growth',
  aiPr: 'pro', competitors: 'pro', searchConsole: 'pro', ownAi: 'pro',
};
function planAllows(u, feature) {
  if (!paymentsLive || !u || u.paid !== true) return true; // free trial: everything
  return (PLAN_RANK[u.plan] || 1) >= (PLAN_RANK[FEATURE_PLAN[feature]] || 1);
}
function keywordLimit(u) { return planAllows(u, 'reachMap') ? 30 : 10; }
function planBlock(res, x, feature) {
  if (x.role !== 'client' || planAllows(x.u, feature)) return false;
  const need = FEATURE_PLAN[feature] === 'pro' ? 'Pro' : 'Growth';
  res.status(403).json({ error: `This is part of the ${need} plan. Open Plans to upgrade.`, upgrade: FEATURE_PLAN[feature] });
  return true;
}
function trialLeft(u) {
  if (!paymentsLive) return Infinity; // before launch: no trial clock
  if (!u || u.paid === true || u.managed || String(u.email || '').toLowerCase() === OWNER) return Infinity;
  const ends = u.trialEnds && u.trialEnds.toDate ? u.trialEnds.toDate() : null;
  if (!ends) return TRIAL_DAYS;
  return Math.ceil((ends - Date.now()) / 86400000);
}
const trialEnded = (u) => trialLeft(u) <= 0;

function wantsJob(job, u) {
  if (!u || u.paused === true || String(u.email || '').toLowerCase() === OWNER) return false;
  if (trialEnded(u)) return false;
  if (job === 'seo') return !!u.seoBusiness && String(u.seoArea || '').length >= 2;
  if (job === 'plan') return isClientDoc(u) || !!(u.connections && (u.connections.google || u.connections.facebook));
  return isClientDoc(u); // digest, monthly
}

async function enqueueAll(job, extra = {}) {
  await refreshLaunch();
  const worker = process.env.WORKER_URL;
  const sa = process.env.TASK_SA;
  if (!worker || !sa) throw new Error('WORKER_URL / TASK_SA not set');
  await token();
  const base = `projects/${cachedProject}/locations/${TASK_REGION}/queues/${TASK_QUEUE}`;
  const url = `https://cloudtasks.googleapis.com/v2/${base}/tasks`;
  const stamp = new Date().toISOString().slice(0, 13).replace(/[^0-9]/g, '');
  let last = null, queued = 0, failed = 0;
  for (;;) {
    let q = db.collection('users').orderBy(admin.firestore.FieldPath.documentId()).limit(500);
    if (last) q = q.startAfter(last);
    const page = await q.get();
    if (page.empty) break;
    last = page.docs[page.docs.length - 1];
    // Start the 60-day clock for anyone new.
    const fresh = page.docs.filter((d) => { const u = d.data(); return !u.trialEnds && trialLeft(u) !== Infinity; });
    if (fresh.length) {
      const b = db.batch();
      const ends = admin.firestore.Timestamp.fromMillis(Date.now() + TRIAL_DAYS * 86400000);
      fresh.forEach((d) => b.update(d.ref, { trialEnds: ends }));
      await b.commit();
    }
    const todo = page.docs.filter((d) => wantsJob(job, d.data()));
    for (let i = 0; i < todo.length; i += 25) {
      await Promise.all(todo.slice(i, i + 25).map(async (d) => {
        const body = Buffer.from(JSON.stringify({ job, uid: d.id, ...extra })).toString('base64');
        const r = await fetch(url, {
          method: 'POST',
          headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ task: {
            // The same name twice in one hour is refused, so a repeated start does not double up.
            name: `${base}/tasks/${job}-${d.id}-${stamp}`,
            httpRequest: { httpMethod: 'POST', url: worker, headers: { 'Content-Type': 'application/json' }, body,
              oidcToken: { serviceAccountEmail: sa, audience: worker } },
          } }),
        });
        if (r.ok || r.status === 409) queued++;
        else { failed++; console.error('enqueue failed', job, d.id, r.status, (await r.text()).slice(0, 200)); }
      }));
    }
    if (page.size < 500) break;
  }
  console.log(`${job}: ${queued} client tasks queued, ${failed} failed`);
  return { job, queued, failed };
}

// One task for one client, run now (used right after Google connect).
async function enqueueOne(job, uid, extra = {}) {
  const worker = process.env.WORKER_URL;
  const sa = process.env.TASK_SA;
  if (!worker || !sa) throw new Error('WORKER_URL / TASK_SA not set');
  await token();
  const base = `projects/${cachedProject}/locations/${TASK_REGION}/queues/${TASK_QUEUE}`;
  const body = Buffer.from(JSON.stringify({ job, uid, ...extra })).toString('base64');
  const r = await fetch(`https://cloudtasks.googleapis.com/v2/${base}/tasks`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ task: { httpRequest: { httpMethod: 'POST', url: worker,
      headers: { 'Content-Type': 'application/json' }, body,
      oidcToken: { serviceAccountEmail: sa, audience: worker } } } }),
  });
  if (!r.ok) throw new Error(`enqueue ${r.status} ${(await r.text()).slice(0, 200)}`);
}

// Step 1 after Google connect: read the Business Profile and fill in the
// business details. Then the client chooses services (or work starts
// straight away if services are already chosen).
async function onboardRead(ref, u) {
  const sref = db.collection('secure').doc(ref.id);
  const sec = (await sref.get()).data() || {};
  const fill = {};
  let profile = null;
  try {
    const at = await googleAccess(sec.googleRefreshToken);
    const accts = (await gget('https://mybusinessaccountmanagement.googleapis.com/v1/accounts', at)).accounts || [];
    const want = String(u.seoBusiness || '').toLowerCase();
    let pick = null, first = null;
    for (const a of accts) {
      const locs = (await gget(`https://mybusinessbusinessinformation.googleapis.com/v1/${a.name}/locations?readMask=name,title,storefrontAddress,categories,websiteUri,phoneNumbers&pageSize=100`, at)).locations || [];
      for (const l of locs) {
        if (!first) first = { a, l };
        if (want && String(l.title || '').toLowerCase().includes(want)) { pick = { a, l }; break; }
      }
      if (pick) break;
    }
    pick = pick || first;
    if (!pick) throw new Error('No Business Profile on this Google account');
    const l = pick.l;
    const ad = l.storefrontAddress || {};
    await sref.set({ gbpAccount: pick.a.name, gbpLocation: l.name }, { merge: true });
    profile = {
      title: String(l.title || '').slice(0, 100),
      address: [...(ad.addressLines || []), ad.locality, ad.postalCode].filter(Boolean).join(', ').slice(0, 200),
      category: String((l.categories && l.categories.primaryCategory && l.categories.primaryCategory.displayName) || '').slice(0, 60),
      website: String(l.websiteUri || '').slice(0, 200),
      phone: String((l.phoneNumbers && l.phoneNumbers.primaryPhone) || '').slice(0, 30),
    };
    const area = [ad.locality, ad.postalCode].filter(Boolean).join(' ');
    if (!u.seoBusiness && profile.title) fill.seoBusiness = profile.title;
    if (!u.seoArea && area) fill.seoArea = area.slice(0, 120);
    if (!u.businessType && profile.category) fill.businessType = profile.category;
    if (!u.seoCountry && /^[A-Z]{2}$/.test(String(ad.regionCode || ''))) fill.seoCountry = ad.regionCode;
  } catch (e) { console.error('onboard read', ref.id, e.message); }
  // Start everything straight away. If no services are chosen yet, switch on
  // the core local services; the client can change them any time.
  const hasServices = Array.isArray(u.services) && u.services.length > 0;
  if (!hasServices) {
    fill.services = ['google_profile', 'review_replies', 'more_reviews', 'maps_ranking', 'website_seo'];
    fill.servicesUpdated = admin.firestore.FieldValue.serverTimestamp();
  }
  await ref.set({ ...fill, onboard: { stage: 'working', profile, autoServices: !hasServices,
    steps: { profile: profile ? 'ok' : 'failed' } } }, { merge: true });
  if (profile) await logActivity(ref, `Google profile read: ${profile.title}. Work started automatically.`);
  return onboardWork(ref);
}

// Step 2: the first round of work, so the client sees real results quickly.
async function onboardWork(ref) {
  const ts = () => admin.firestore.FieldValue.serverTimestamp();
  const step = (k, v) => ref.update({ [`onboard.steps.${k}`]: v });
  await ref.set({ onboard: { stage: 'working', workAt: ts(),
    steps: { seo: 'running', search: 'waiting', profileFix: 'waiting', ai: 'waiting', plan: 'waiting' } } }, { merge: true });
  let u = (await ref.get()).data() || {};
  if (u.seoBusiness && String(u.seoArea || '').length >= 2) {
    try { await checkAndSave(ref, u); await step('seo', 'ok'); } catch (e) { console.error('onboard seo', ref.id, e.message); await step('seo', 'failed'); }
  } else await step('seo', 'skipped');
  await step('search', 'running');
  u = (await ref.get()).data() || {};
  let found = false;
  try { await gscFor(ref, u); found = true; } catch (e) { console.error('onboard gsc', ref.id, e.message); }
  try { await ga4For(ref, u); found = true; } catch (e) { console.error('onboard ga4', ref.id, e.message); }
  await step('search', found ? 'ok' : 'skipped');
  // Google profile fixes (description, categories, services, photo ideas).
  await step('profileFix', 'running');
  try { u = (await ref.get()).data() || {}; await runAiProfile(ref, u); await step('profileFix', 'ok'); } catch (e) { console.error('onboard profile', ref.id, e.message); await step('profileFix', 'failed'); }
  // Is the business recommended by AI search (ChatGPT-style answers)?
  await step('ai', 'running');
  try { u = (await ref.get()).data() || {}; await runAiVisibility(ref, u); await step('ai', 'ok'); } catch (e) { console.error('onboard ai', ref.id, e.message); await step('ai', e.message === 'no area' ? 'skipped' : 'failed'); }
  await step('plan', 'running');
  try { u = (await ref.get()).data() || {}; await makeActionPlan(ref, u); await step('plan', 'ok'); } catch (e) { console.error('onboard plan', ref.id, e.message); await step('plan', 'failed'); }
  await ref.update({ 'onboard.stage': 'done', 'onboard.doneAt': ts() });
  await logActivity(ref, 'First results ready after connecting Google.');
  return 'done';
}

// The client chose services: start the first round of work.
functions.http('startWork', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(x.u.connections && x.u.connections.google)) return res.status(400).json({ error: 'Please connect Google first.' });
  if (x.u.paused === true || trialEnded(x.u)) return res.status(403).json({ error: 'This account is not active.' });
  const ob = x.u.onboard || {};
  if (ob.stage === 'working' && ob.workAt && Date.now() - ob.workAt.toMillis() < 20 * 60 * 1000) return res.json({ ok: true, already: true });
  await x.ref.set({ onboard: { stage: 'working', workAt: admin.firestore.FieldValue.serverTimestamp(),
    steps: { seo: 'waiting', search: 'waiting', profileFix: 'waiting', ai: 'waiting', plan: 'waiting' } } }, { merge: true });
  try { await enqueueOne('onboardWork', x.ref.id); } catch (e) {
    console.error('startWork', x.ref.id, e.message);
    await x.ref.set({ onboard: { stage: 'choose' } }, { merge: true });
    return res.status(500).json({ error: 'Could not start. Please try again.' });
  }
  return res.json({ ok: true });
});

async function runClientJob(job, ref, payload = {}) {
  aiUid = ref.id;
  await refreshLaunch();
  const snap = await ref.get();
  if (!snap.exists) return 'gone';
  const u = snap.data();
  if (u.demo === true) return 'demo skipped';
  if (job === 'onboard' || job === 'onboardWork') {
    if (u.paused === true || trialEnded(u)) return 'skipped';
    return job === 'onboard' ? onboardRead(ref, u) : onboardWork(ref);
  }
  if (!wantsJob(job, u)) return 'skipped';
  if (job === 'seo') { await checkAndSave(ref, u); return 'ok'; }
  if (job === 'digest') {
    const left = trialLeft(u);
    if ([7, 3, 1].includes(left) && u.trialEnds && (u.digestState || {}).trialNote !== left) {
      const ends = u.trialEnds.toDate().toLocaleDateString('en-GB', { day: 'numeric', month: 'long', timeZone: 'Europe/London' });
      await ref.collection('messages').add({
        text: `🎁 Your free trial ends in ${left} ${left === 1 ? 'day' : 'days'} (${ends}). To keep your posts, reports and review replies going, reply here or tap "Start my plan" in My Services.`,
        by: 'auto', byName: 'Meghna Marketing', fromTeam: true, auto: true,
        at: admin.firestore.FieldValue.serverTimestamp(),
      });
      await ref.set({ digestState: { trialNote: left } }, { merge: true });
    }
    return (await digestFor(snap)) ? 'sent' : 'skipped';
  }
  if (job === 'plan') {
    if (u.connections && u.connections.facebook) {
      try { await metaSync(ref); } catch (e) { console.error('meta weekly', ref.id, e.message); }
    }
    if (u.seoBusiness && planAllows(u, 'aiPr')) {
      try { await prMonitorFor(ref, u); } catch (e) { console.error('pr weekly', ref.id, e.message); }
    }
    try { await googleReachSync(ref, u); } catch (e) { console.error('gbp reach weekly', ref.id, e.message); }
    if (u.connections && u.connections.google) {
      try { await gscFor(ref, u); } catch (e) { console.error('gsc weekly', ref.id, e.message); }
      try { await ga4For(ref, u); } catch (e) { console.error('ga4 weekly', ref.id, e.message); }
    }
    if (!isClientDoc(u)) return 'data only';
    const items = await makeActionPlan(ref, u);
    await ref.collection('messages').add({
      text: `🗓️ Your 3 actions for this week:\n${items.map((it, i) => `${i + 1}. ${it.title}`).join('\n')}\nOpen My Services to see how.`,
      by: 'auto', byName: 'Meghna Marketing', fromTeam: true, auto: true,
      at: admin.firestore.FieldValue.serverTimestamp(),
    });
    return 'ok';
  }
  if (job === 'monthly') {
    const month = /^\d{4}-\d{2}$/.test(String(payload.month || '')) ? payload.month : new Date().toISOString().slice(0, 7);
    if ((u.lastMonthly || {}).month === month) return 'already sent'; // safe to retry
    const label = new Date(`${month}-01T00:00:00Z`).toLocaleString('en-GB', { month: 'long', year: 'numeric', timeZone: 'UTC' });
    const m = await monthSummary(ref, u, month);
    const sign = (n) => (n > 0 ? `+${n}` : `${n}`);
    const lines = [`📊 Your ${label} report is ready.`];
    // Automatic monthly PDF report, if the team switched it on for this client.
    const ar = u.autoReport || {};
    if (Array.isArray(ar.sections) && ar.sections.length) {
      await ref.collection('reports').add({
        title: String(ar.title || 'Monthly report').slice(0, 80), month,
        sections: ar.sections.slice(0, 15).map(String), business: String(u.seoBusiness || u.name || '').slice(0, 100),
        by: 'auto', at: admin.firestore.FieldValue.serverTimestamp(),
      });
      lines.push(`📄 Your full PDF report is in My Services > My reports.`);
    }
    if (ar.sections && ar.sections.length) await addAlerts(ref, [`Your ${label} report is ready in My Services > My reports.`], 'report');
    try { await listingsScanFor(ref, u); } catch (e) { console.error('monthly listings', ref.id, e.message); }
    try {
      if (u.autoBlog === true && (u.miniSite || {}).on === true) {
        const a = await writeArticle(ref, u, '');
        await ref.collection('articles').doc(a.id).update({ status: 'published' });
        await addAlerts(ref, [`New article on your website: "${a.title}".`], 'info');
      }
    } catch (e) { console.error('monthly article', ref.id, e.message); }
    try { if ((u.seoData || {}).website && planAllows(u, 'website')) await siteAuditFor(ref, u); } catch (e) { console.error('monthly site', ref.id, e.message); }
    if (m.rating) lines.push(`⭐ Google rating ${m.rating}${m.reviewsGained != null ? `, ${sign(m.reviewsGained)} reviews` : ''}.`);
    if (m.mapScore != null) lines.push(`📍 Map visibility ${m.mapScore}/100${m.mapChange != null ? ` (${sign(m.mapChange)})` : ''}.`);
    if (m.sales > 0) lines.push(`📈 Sales added this month: ${m.sales.toFixed(2)} from ${m.orders} orders.`);
    lines.push(`📅 ${m.posts} posts approved or published. 🎉 ${m.newCustomers} new customers joined your list.`);
    if (m.orders) lines.push(`🛵 Online orders: ${m.orders}, sales ${m.sales.toFixed(2)}.`);
    if (m.nps != null) lines.push(`💬 Customer score (NPS) ${m.nps} from ${m.feedback} answers.`);
    // Proof: this month against last month.
    try {
      const pd = new Date(Date.UTC(Number(month.slice(0, 4)), Number(month.slice(5, 7)) - 2, 1)).toISOString().slice(0, 7);
      const p = await monthSummary(ref, u, pd);
      const vs = (now, before, money = '') => {
        const f = (n) => (money ? `${money}${Number(n).toFixed(0)}` : `${n}`);
        if (!before) return f(now);
        const pc = Math.round(((now - before) / before) * 100);
        return `${f(now)} (${pc >= 0 ? '+' : ''}${pc}% vs last month)`;
      };
      const proof = [];
      if (m.linkClicks || p.linkClicks) proof.push(`🔗 Tracked link clicks: ${vs(m.linkClicks, p.linkClicks)}`);
      if (m.tillSales || p.tillSales) proof.push(`💷 Till sales: ${vs(m.tillSales, p.tillSales, `${m.tillCurrency || p.tillCurrency} `)}`);
      if (m.sales || p.sales) proof.push(`🛵 Online sales: ${vs(m.sales, p.sales)}`);
      if (m.published || p.published) proof.push(`📣 Posts published: ${vs(m.published, p.published)}`);
      if (m.newCustomers || p.newCustomers) proof.push(`🎉 New customers on your list: ${vs(m.newCustomers, p.newCustomers)}`);
      if (m.roas != null) proof.push(`📈 Ads: £${m.adSpend.toFixed(0)} spent, ${m.roas}× back in sales${m.costPerOrder != null ? `, £${m.costPerOrder.toFixed(2)} per order` : ''}`);
      if (proof.length) lines.push('', 'Proof of results:', ...proof);
      m.prev = { month: pd, linkClicks: p.linkClicks, tillSales: p.tillSales, sales: p.sales, published: p.published, newCustomers: p.newCustomers };
    } catch (e) { console.error('monthly proof', ref.id, e.message); }
    lines.push('Open Monthly Report for the full report and PDF.');
    await ref.set({ lastMonthly: { ...m, month, at: admin.firestore.FieldValue.serverTimestamp() } }, { merge: true });
    await ref.collection('messages').add({
      text: lines.join('\n'), by: 'auto', byName: 'Meghna Marketing', fromTeam: true, auto: true,
      at: admin.firestore.FieldValue.serverTimestamp(),
    });
    return 'ok';
  }
  return 'unknown job';
}

// Worker: one client, one job. Called only by Cloud Tasks (private function).
functions.http('clientTask', async (req, res) => {
  aiUid = null;
  const b = req.body || {};
  const uid = String(b.uid || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(uid) || !['seo', 'digest', 'plan', 'monthly', 'onboard', 'onboardWork'].includes(b.job)) {
    return res.status(400).json({ error: 'bad task' });
  }
  try {
    const uref = db.collection('users').doc(uid);
    if ((await uref.get()).get('demo') === true) return res.json({ ok: true, result: 'demo skipped' });
    const result = await runClientJob(b.job, uref, b);
    return res.json({ ok: true, result });
  } catch (e) {
    console.error('clientTask failed', b.job, uid, e.message);
    return res.status(500).json({ error: e.message }); // Cloud Tasks retries it
  }
});

// Scheduled starters (same names and schedules as before).
functions.http('weeklyLocalSeo', async (req, res) => res.json(await enqueueAll('seo')));
functions.http('dailyDigest', async (req, res) => res.json(await enqueueAll('digest')));
functions.http('weeklyActionPlan', async (req, res) => res.json(await enqueueAll('plan')));
functions.http('monthlyReport', async (req, res) => {
  aiUid = null;
  const now = new Date();
  const prev = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - 1, 1));
  return res.json(await enqueueAll('monthly', { month: prev.toISOString().slice(0, 7) }));
});


// ===================== Alerts (the bell in the app) =====================
async function addAlerts(ref, texts, kind = 'info') {
  const list = (texts || []).map((t) => String(t).slice(0, 300)).filter(Boolean).slice(0, 10);
  if (!list.length) return;
  const b = db.batch();
  for (const text of list) {
    b.set(ref.collection('alerts').doc(), { text, kind, read: false, at: admin.firestore.FieldValue.serverTimestamp() });
  }
  await b.commit().catch((e) => console.error('alerts', e.message));
  // Also on WhatsApp, if the client gave a number and the WhatsApp Business API is set up.
  try {
    const u = (await ref.get()).data() || {};
    const to = String(u.whatsappAlerts || '').replace(/[^0-9]/g, '');
    if (to.length >= 8) {
      const [tok, phoneId] = await Promise.all([secret('whatsapp-token'), secret('whatsapp-phone-id')]);
      for (const text of list.slice(0, 3)) {
        const r = await fetch(`https://graph.facebook.com/v21.0/${phoneId}/messages`, {
          method: 'POST', headers: { Authorization: `Bearer ${tok}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ messaging_product: 'whatsapp', to, type: 'template',
            template: { name: 'meghna_alert', language: { code: 'en' }, components: [{ type: 'body', parameters: [{ type: 'text', text: text.slice(0, 900) }] }] } }),
        });
        if (!r.ok) { console.error('whatsapp alert', ref.id, r.status, (await r.text()).slice(0, 200)); break; }
      }
    }
  } catch (_) { /* WhatsApp not set up yet */ }
}

// ===================== Listings check (name, address, phone everywhere) =====================
const LISTING_GLOBAL = [["google", "Google Business Profile", "google.com/maps", false], ["apple", "Apple Business Connect (Apple Maps)", "maps.apple.com", false], ["bing", "Bing Places", "bing.com/maps", false], ["facebook", "Facebook", "facebook.com", false], ["instagram", "Instagram", "instagram.com", false], ["tripadvisor", "Tripadvisor", "tripadvisor.com", true], ["foursquare", "Foursquare", "foursquare.com", false], ["trustpilot", "Trustpilot", "trustpilot.com", false]];
const LISTING_BY_COUNTRY = {"GB": [["yelp", "Yelp", "yelp.co.uk", false], ["yell", "Yell", "yell.com", false], ["thomson", "Thomson Local", "thomsonlocal.com", false], ["nextdoor", "Nextdoor", "nextdoor.co.uk", false], ["cylex", "Cylex UK", "cylex-uk.co.uk", false], ["hotfrog", "Hotfrog", "hotfrog.co.uk", false], ["freeindex", "FreeIndex", "freeindex.co.uk", false], ["scoot", "Scoot", "scoot.co.uk", false], ["192", "192.com", "192.com", false], ["ubereats", "Uber Eats", "ubereats.com", true], ["deliveroo", "Deliveroo", "deliveroo.co.uk", true], ["justeat", "Just Eat", "just-eat.co.uk", true]], "IE": [["yelp", "Yelp", "yelp.ie", false], ["goldenpages", "Golden Pages", "goldenpages.ie", false], ["ubereats", "Uber Eats", "ubereats.com", true], ["deliveroo", "Deliveroo", "deliveroo.ie", true], ["justeat", "Just Eat", "just-eat.ie", true]], "IN": [["justdial", "Justdial", "justdial.com", false], ["sulekha", "Sulekha", "sulekha.com", false], ["indiamart", "IndiaMART", "indiamart.com", false], ["magicpin", "magicpin", "magicpin.in", false], ["zomato", "Zomato", "zomato.com", true], ["swiggy", "Swiggy", "swiggy.com", true], ["ondc", "ONDC (Paytm, Magicpin and more)", "ondc.org", false], ["amazonin", "Amazon India", "amazon.in", false], ["flipkart", "Flipkart", "flipkart.com", false]], "US": [["yelp", "Yelp", "yelp.com", false], ["bbb", "Better Business Bureau", "bbb.org", false], ["yellowpages", "Yellow Pages", "yellowpages.com", false], ["nextdoor", "Nextdoor", "nextdoor.com", false], ["opentable", "OpenTable", "opentable.com", true], ["doordash", "DoorDash", "doordash.com", true], ["grubhub", "Grubhub", "grubhub.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "CA": [["yelp", "Yelp", "yelp.ca", false], ["yellowpages", "Yellow Pages Canada", "yellowpages.ca", false], ["bbb", "Better Business Bureau", "bbb.org", false], ["doordash", "DoorDash", "doordash.com", true], ["skip", "SkipTheDishes", "skipthedishes.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "AU": [["yelp", "Yelp", "yelp.com.au", false], ["yellowpages", "Yellow (Australia)", "yellowpages.com.au", false], ["truelocal", "True Local", "truelocal.com.au", false], ["menulog", "Menulog", "menulog.com.au", true], ["doordash", "DoorDash", "doordash.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "NZ": [["yellownz", "Yellow NZ", "yellow.co.nz", false], ["finda", "Finda", "finda.co.nz", false], ["doordash", "DoorDash", "doordash.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "AE": [["yellowpagesae", "Yellow Pages UAE", "yellowpages-uae.com", false], ["talabat", "talabat", "talabat.com", true], ["deliveroo", "Deliveroo", "deliveroo.ae", true]], "SG": [["grabfood", "GrabFood", "food.grab.com", true], ["foodpanda", "foodpanda", "foodpanda.sg", true], ["shopee", "Shopee", "shopee.sg", false]], "MY": [["grabfood", "GrabFood", "food.grab.com", true], ["foodpanda", "foodpanda", "foodpanda.my", true], ["shopee", "Shopee", "shopee.com.my", false], ["lazada", "Lazada", "lazada.com.my", false]], "LK": [["pickme", "PickMe Food", "pickme.lk", true], ["daraz", "Daraz", "daraz.lk", false]], "ZA": [["mrd", "Mr D", "mrdfood.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "DE": [["yelp", "Yelp", "yelp.de", false], ["lieferando", "Lieferando", "lieferando.de", true], ["wolt", "Wolt", "wolt.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "AT": [["lieferando", "Lieferando", "lieferando.at", true], ["wolt", "Wolt", "wolt.com", true]], "NL": [["thuisbezorgd", "Thuisbezorgd", "thuisbezorgd.nl", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "FR": [["pagesjaunes", "PagesJaunes", "pagesjaunes.fr", false], ["deliveroo", "Deliveroo", "deliveroo.fr", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "ES": [["glovo", "Glovo", "glovoapp.com", true], ["justeat", "Just Eat", "just-eat.es", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "IT": [["glovo", "Glovo", "glovoapp.com", true], ["justeat", "Just Eat", "justeat.it", true], ["deliveroo", "Deliveroo", "deliveroo.it", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "PT": [["glovo", "Glovo", "glovoapp.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "BE": [["deliveroo", "Deliveroo", "deliveroo.be", true], ["takeaway", "Takeaway.com", "takeaway.com", true], ["ubereats", "Uber Eats", "ubereats.com", true]], "_": [["yelp", "Yelp", "yelp.com", false]], "PK": [["daraz", "Daraz", "daraz.pk", false], ["foodpanda", "foodpanda", "foodpanda.pk", true], ["olx", "OLX", "olx.com.pk", false]], "BD": [["daraz", "Daraz", "daraz.com.bd", false], ["foodpanda", "foodpanda", "foodpanda.com.bd", true], ["pathao", "Pathao Food", "pathao.com", true]], "NP": [["daraz", "Daraz", "daraz.com.np", false], ["foodmandu", "Foodmandu", "foodmandu.com", true]], "KE": [["jumia", "Jumia", "jumia.co.ke", false], ["glovo", "Glovo", "glovoapp.com", true], ["boltfood", "Bolt Food", "food.bolt.eu", true], ["ubereats", "Uber Eats", "ubereats.com", true], ["yellowke", "Yellow Pages Kenya", "yellowpageskenya.com", false]], "NG": [["jumia", "Jumia", "jumia.com.ng", false], ["glovo", "Glovo", "glovoapp.com", true], ["boltfood", "Bolt Food", "food.bolt.eu", true], ["chowdeck", "Chowdeck", "chowdeck.com", true], ["vconnect", "VConnect", "vconnect.com", false]], "GH": [["jumia", "Jumia", "jumia.com.gh", false], ["glovo", "Glovo", "glovoapp.com", true], ["boltfood", "Bolt Food", "food.bolt.eu", true]], "UG": [["jumia", "Jumia", "jumia.ug", false], ["glovo", "Glovo", "glovoapp.com", true]], "EG": [["jumia", "Jumia", "jumia.com.eg", false], ["talabat", "talabat", "talabat.com", true], ["elmenus", "elmenus", "elmenus.com", true]], "MA": [["jumia", "Jumia", "jumia.ma", false], ["glovo", "Glovo", "glovoapp.com", true]], "PH": [["shopee", "Shopee", "shopee.ph", false], ["grabfood", "GrabFood", "food.grab.com", true], ["foodpanda", "foodpanda", "foodpanda.ph", true], ["lazada", "Lazada", "lazada.com.ph", false]], "ID": [["shopee", "Shopee", "shopee.co.id", false], ["grabfood", "GrabFood", "food.grab.com", true], ["tokopedia", "Tokopedia", "tokopedia.com", false], ["gofood", "GoFood", "gojek.com", true]], "VN": [["shopee", "Shopee", "shopee.vn", false], ["grabfood", "GrabFood", "food.grab.com", true], ["lazada", "Lazada", "lazada.vn", false]], "TH": [["shopee", "Shopee", "shopee.co.th", false], ["grabfood", "GrabFood", "food.grab.com", true], ["lineman", "LINE MAN", "lineman.line.me", true]]};
const digitsTail = (s) => String(s || '').replace(/\D/g, '').slice(-9);
const squash = (s) => String(s || '').toLowerCase().normalize('NFKD').replace(/[^a-z0-9]/g, '');
function postcodeOf(s) {
  const t = String(s || '').toUpperCase();
  const uk = t.match(/\b[A-Z]{1,2}\d[A-Z\d]?\s*\d[A-Z]{2}\b/);
  if (uk) return uk[0].replace(/\s/g, '');
  const n = t.match(/\b\d{5,6}\b/);
  return n ? n[0] : '';
}

async function listingsScanFor(ref, u) {
  const d = u.seoData || {};
  const name = String(d.name || u.seoBusiness || '').trim();
  const address = String(d.address || u.seoArea || '').trim();
  const phone = String(u.bizPhone || d.phone || u.phone || '').trim();
  if (!name || !address) throw new Error('Run the Local SEO check first so we know your exact details.');
  const kind = String(d.kind || u.businessType || '').toLowerCase();
  const food = /restaurant|takeaway|cafe|food|bar|pub|bakery/.test(kind);
  const iso = String(u.seoCountry || 'GB').toUpperCase();
  const sites = [...LISTING_GLOBAL, ...(LISTING_BY_COUNTRY[iso] || LISTING_BY_COUNTRY._)]
    .filter((x) => x[0] !== 'google' && (!x[3] || food));
  const pc = postcodeOf(address);
  const short = name.split(/\s+/).slice(0, 2).join(' ');
  // One small search per site (a few at a time): far more reliable than asking about many sites at once.
  const askOne = (x) => `Use Google Search to find this business's own page on ${x[2]} (${x[1]}). Try searches like: site:${x[2]} "${short}" ${pc || address}\n` +
    `Business: ${name} (it may be listed under a shorter or older name, such as "${short}")\nAddress: ${address}\nPhone: ${phone || 'unknown'}\nWebsite: ${d.website || 'unknown'}\n\n` +
    'Only count it if the page is on that website and is clearly this business at this address (an old address of the same business counts). Never invent details.\n' +
    `Reply with JSON only: {"id":"${x[0]}","found":true,"url":"...","name":"...","address":"...","phone":"..."} using what the page shows, or {"id":"${x[0]}","found":false}`;
  const rows = {};
  const skipped = new Set();
  let done = 0;
  // All sites at once, each with a time limit, so the whole check fits well inside the server's limit.
  const limit = (pr, ms) => Promise.race([pr, new Promise((_, no) => setTimeout(() => no(new Error('took too long')), ms))]);
  for (let k = 0; k < sites.length; k += 20) {
    const group = sites.slice(k, k + 20);
    const res = await Promise.allSettled(group.map((x) => limit(gemini(askOne(x), { search: true, temperature: 0.1, maxTokens: 4096 }), 150000)));
    res.forEach((a, n) => {
      const id = group[n][0];
      if (a.status !== 'fulfilled') { skipped.add(id); console.error('listings', id, a.reason && a.reason.message); return; }
      done++;
      const m = String(a.value.text).match(/\{[\s\S]*\}/);
      try { const r = JSON.parse(m ? m[0] : '{}'); if (r && typeof r === 'object') rows[id] = { ...r, id }; } catch (_) { /* not found */ }
    });
  }
  if (!done) throw new Error('AI failed for every site');
  const myPc = pc, myPhone = digitsTail(phone), myName = squash(name);
  const existing = Object.fromEntries((await ref.collection('listings').get()).docs.map((x) => [x.id, x.data()]));
  const b = db.batch();
  const problems = [];
  let ok = 0, fix = 0, missing = 0;
  for (const [id, label] of sites) {
    if (skipped.has(id)) continue; // that group could not be checked this time
    const r = rows[id];
    const prev = existing[id] || {};
    const data = { by: 'auto', at: admin.firestore.FieldValue.serverTimestamp() };
    if (!r || r.found === false || !cleanUrl(r.url)) {
      if (prev.status === 'listed' && prev.by && prev.by !== 'auto') continue; // the team confirmed it by hand
      Object.assign(data, { status: 'missing', issue: 'Our search could not find it. Tap the search icon to check by hand, then add it if it is really missing.', url: '' });
      missing++;
    } else {
      const issues = [];
      const n = squash(r.name);
      if (n && myName && !(n.includes(myName.slice(0, 8)) || myName.includes(n.slice(0, 8)))) issues.push(`name shows "${String(r.name).slice(0, 60)}"`);
      const pc = postcodeOf(r.address);
      if (myPc && pc && pc !== myPc) issues.push(`address shows "${String(r.address).slice(0, 80)}"`);
      const ph = digitsTail(r.phone);
      if (myPhone && ph && ph !== myPhone) issues.push(`phone shows "${String(r.phone).slice(0, 30)}"`);
      if (issues.length) { fix++; problems.push(`${label}: ${issues.join(', ')}`); }
      else ok++;
      Object.assign(data, {
        status: issues.length ? 'fix' : 'listed', url: cleanUrl(r.url),
        issue: issues.length ? `Update it: ${issues.join('; ')}.` : '',
        found: { name: String(r.name || '').slice(0, 100), address: String(r.address || '').slice(0, 200), phone: String(r.phone || '').slice(0, 40) },
      });
    }
    b.set(ref.collection('listings').doc(id), data, { merge: true });
  }
  await b.commit();
  await ref.set({ listingsScan: { ok, fix, missing, at: admin.firestore.FieldValue.serverTimestamp() } }, { merge: true });
  await logActivity(ref, `Listings checked: ${ok} correct, ${fix} need fixing, ${missing} missing.`);
  if (problems.length) await addAlerts(ref, [`${problems.length} listing${problems.length > 1 ? 's show' : ' shows'} wrong details: ${problems.slice(0, 3).join(' · ')}. Open Listings to fix.`], 'listings');
  return { ok, fix, missing };
}

functions.http('listingsScan', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`lst_${x.ref.id}`, 3))) return res.status(429).json({ error: 'You can run this 3 times a day. Please try tomorrow.' });
  try {
    return res.json({ ok: true, ...(await listingsScanFor(x.ref, x.u)) });
  } catch (e) {
    console.error('listingsScan', e.message);
    await giveBack(`lst_${x.ref.id}`);
    return res.status(500).json({ error: e.message.startsWith('Run the') ? e.message : 'Could not check listings right now. Please try again later.' });
  }
});

// ===================== Website check =====================
async function siteAuditFor(ref, u) {
  const d = u.seoData || {};
  let url = String(d.website || u.website || '').trim();
  if (!url) throw new Error('No website found. Add your website to your Google profile, then run Local SEO.');
  if (!/^https?:\/\//i.test(url)) url = `https://${url}`;
  const UA = { 'User-Agent': 'Mozilla/5.0 (compatible; MeghnaMarketingCheck/1.0)' };
  const checks = [];
  const add = (name, ok, tip, w = 1) => checks.push({ name, ok: !!ok, tip: ok ? '' : tip, w });
  const t0 = Date.now();
  let r = null, html = '', finalUrl = url;
  try {
    r = await fetch(url, { redirect: 'follow', headers: UA, signal: AbortSignal.timeout(20000) });
    html = (await r.text()).slice(0, 3000000);
    finalUrl = r.url || url;
  } catch (e) { /* recorded below */ }
  const ms = Date.now() - t0;
  add('Website opens', r && r.ok, r ? `The site gives error ${r.status}. Ask your web person to fix it.` : 'The website did not open. Check the address on your Google profile.', 3);
  if (r && r.ok) {
    const low = html.toLowerCase();
    const title = ((html.match(/<title[^>]*>([\s\S]*?)<\/title>/i) || [])[1] || '').replace(/\s+/g, ' ').trim();
    const desc = ((html.match(/<meta[^>]+name=["']description["'][^>]*>/i) || [''])[0].match(/content=["']([^"']*)["']/i) || [])[1] || '';
    const h1 = (html.match(/<h1[\s>]/gi) || []).length;
    const biz = String(d.name || u.seoBusiness || 'Your business');
    const area = String(u.seoArea || '').split(',')[0];
    add('Secure (https)', finalUrl.startsWith('https://'), 'Turn on HTTPS (a free SSL certificate). Browsers warn people about sites without it.', 2);
    add('Page title', title.length >= 10 && title.length <= 65,
      title ? `Your title is ${title.length} characters. Keep it 10–65, with what you do and where, e.g. "${biz} | ${d.kind || 'business'} in ${area}".`
        : `Add a page title, e.g. "${biz} | ${d.kind || 'business'} in ${area}".`, 2);
    add('Search description', desc.length >= 50 && desc.length <= 160,
      desc ? `Your description is ${desc.length} characters. Aim for 50–160 that sell a visit.` : 'Add a meta description (50–160 characters) saying what you offer and where.', 1);
    add('Main heading (H1)', h1 === 1, h1 ? `The page has ${h1} main headings. Use exactly one.` : 'Add one main heading (H1) with what you do and where.', 1);
    add('Works on phones', /<meta[^>]+name=["']viewport["']/i.test(html), 'Add a mobile viewport tag so the site fits phones. Most customers visit on a phone.', 2);
    add('Business details for Google (schema)', /application\/ld\+json/i.test(html), 'Add the schema code from Website Tools so Google and AI tools read your details.', 1);
    const ph = digitsTail(d.phone || u.phone);
    add('Phone number on the page', !ph || html.replace(/\D/g, '').includes(ph), 'Show your phone number on the home page, the same as on Google.', 1);
    const pc = postcodeOf(d.address);
    add('Address on the page', !pc || html.toUpperCase().replace(/\s/g, '').includes(pc), 'Show your full address (with postcode) on the home page, the same as on Google.', 1);
    const imgs = html.match(/<img\b[^>]*>/gi) || [];
    const noAlt = imgs.filter((t) => !/\balt=["'][^"']+["']/i.test(t)).length;
    add('Image descriptions', noAlt <= 2, `${noAlt} of ${imgs.length} images have no description (alt text). Describe each, e.g. "lamb biryani at ${biz}".`, 1);
    add('Page size', html.length < 600000, `The page code is ${Math.round(html.length / 1024)} KB. Remove unused plugins and scripts.`, 1);
    const origin = new URL(finalUrl).origin;
    const head = async (h) => {
      try {
        let x = await fetch(h, { method: 'HEAD', redirect: 'follow', headers: UA, signal: AbortSignal.timeout(8000) });
        if (x.status === 405 || x.status === 403) x = await fetch(h, { redirect: 'follow', headers: UA, signal: AbortSignal.timeout(8000) });
        return x.status;
      } catch (_) { return 0; }
    };
    const [robots, sitemap] = await Promise.all([head(`${origin}/robots.txt`), head(`${origin}/sitemap.xml`)]);
    add('Sitemap for Google', sitemap > 0 && sitemap < 400, 'Add a sitemap.xml and submit it in Google Search Console so all pages get found.', 1);
    const links = [...new Set([...html.matchAll(/<a\b[^>]*href=["']([^"'#]+)["']/gi)].map((m) => {
      try { return new URL(m[1], finalUrl).href; } catch (_) { return ''; }
    }).filter((h) => h.startsWith(origin) && !/\.(jpg|jpeg|png|gif|pdf|webp|svg)(\?|$)/i.test(h)))].slice(0, 15);
    const statuses = await Promise.all(links.map(head));
    const broken = links.filter((_, i) => statuses[i] >= 400);
    add('No broken links', !broken.length, `Broken link${broken.length > 1 ? 's' : ''}: ${broken.slice(0, 3).map((h) => h.replace(origin, '') || '/').join(', ')}. Fix or remove them.`, 1);
    // Text a visitor actually sees (scripts, styles and noscript removed).
    const seen = html.replace(/<(script|style|noscript|svg|template)\b[\s\S]*?<\/\1>/gi, ' ').replace(/<!--[\s\S]*?-->/g, ' ')
      .replace(/<[^>]+>/g, ' ').replace(/&nbsp;|&#160;/g, ' ').replace(/\s+/g, ' ');
    const rawLinks = [...new Set((seen.match(/https?:\/\/[^\s"'<>]{12,}/g) || []))];
    add('No web addresses showing as text', !rawLinks.length,
      `Visitors can see raw web address${rawLinks.length > 1 ? 'es' : ''} on the page (e.g. ${rawLinks[0] ? rawLinks[0].slice(0, 60) : ''}). Hide ${rawLinks.length > 1 ? 'them' : 'it'} or turn ${rawLinks.length > 1 ? 'them' : 'it'} into proper buttons.`, 1);
    const offers = [...new Set((seen.match(/\b\d{1,2}\s?%\s?off\b/gi) || []).map((o) => o.replace(/\s/g, '').toLowerCase()))];
    add('One clear offer', offers.length <= 1,
      `The page shows different offers (${offers.join(', ')}). Pick one and add short terms so customers aren't confused.`, 1);
    const anchors = [...html.matchAll(/<a\b[^>]*>([\s\S]*?)<\/a>/gi)].map((m) => m[1].replace(/<[^>]+>/g, ' ')).join(' | ');
    add('Book, order or call button', /\b(book|reserve|order|call|enquire|get a quote|buy)\b/i.test(anchors) || /href=["']tel:/i.test(html),
      'Add a clear button near the top: Book a table, Order online or Call us. Most visitors decide in seconds.', 1);
    add('Opening hours on the page', /opening hours|open(ing)? times|\b(mon|tue|wed|thu|fri|sat|sun)[a-z]*\b[^.]{0,30}\d{1,2}(:\d{2})?\s*(am|pm)/i.test(seen),
      'Show your opening hours on the home page, the same as on Google.', 1);
    void robots; void low;
  }
  let speed = null, lcp = '';
  try {
    const ps = await (await fetch(`https://www.googleapis.com/pagespeedonline/v5/runPagespeed?url=${encodeURIComponent(finalUrl)}&strategy=mobile&category=performance`,
      { signal: AbortSignal.timeout(70000) })).json();
    const lr = ps.lighthouseResult || {};
    if (lr.categories && lr.categories.performance) speed = Math.round(lr.categories.performance.score * 100);
    lcp = ((lr.audits || {})['largest-contentful-paint'] || {}).displayValue || '';
  } catch (e) { console.error('pagespeed', e.message); }
  if (speed != null) add('Fast on phones', speed >= 50, `Phone speed score is ${speed}/100${lcp ? ` (main content shows after ${lcp})` : ''}. Compress big photos and remove unused plugins.`, 3);
  else if (r && r.ok) add('Loads quickly', ms < 4000, `The page took ${(ms / 1000).toFixed(1)} seconds to load. Compress big photos and remove unused plugins.`, 2);
  const tot = checks.reduce((a, c) => a + c.w, 0);
  const score = tot ? Math.round((100 * checks.reduce((a, c) => a + (c.ok ? c.w : 0), 0)) / tot) : 0;
  await ref.set({ siteAudit: { url: finalUrl, score, speed, lcp, ms, checks, at: admin.firestore.FieldValue.serverTimestamp() } }, { merge: true });
  const bad = checks.filter((c) => !c.ok).length;
  await logActivity(ref, `Website checked: ${score}/100, ${bad} thing${bad === 1 ? '' : 's'} to fix.`);
  if (score < 60) await addAlerts(ref, [`Your website scored ${score}/100. Open Website Tools to see what to fix.`], 'website');
  return { score, bad };
}

functions.http('siteAudit', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (planBlock(res, x, 'website')) return;
  if (!(await underLimit(`site_${x.ref.id}`, 5))) return res.status(429).json({ error: 'You can run this 5 times a day. Please try tomorrow.' });
  try {
    return res.json({ ok: true, ...(await siteAuditFor(x.ref, x.u)) });
  } catch (e) {
    console.error('siteAudit', e.message);
    return res.status(500).json({ error: e.message.startsWith('No website') ? e.message : 'Could not check the website right now. Please try again later.' });
  }
});

// ===================== Card payments (Stripe) =====================
const CURRENCY = { GB: 'gbp', IN: 'inr', US: 'usd', CA: 'cad', AU: 'aud', NZ: 'nzd', SG: 'sgd', MY: 'myr', AE: 'aed', LK: 'lkr', ZA: 'zar' };
const EURO = ['IE', 'DE', 'FR', 'NL', 'ES', 'IT', 'PT', 'BE', 'AT', 'FI', 'GR', 'LU'];
const PLAN_NAMES = { basic: 'Basic', growth: 'Growth', pro: 'Pro' };

async function stripeApi(path, params) {
  const key = await secret('stripe-secret');
  const r = await fetch(`https://api.stripe.com/v1/${path}`, {
    method: params ? 'POST' : 'GET',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/x-www-form-urlencoded' },
    body: params ? new URLSearchParams(params).toString() : undefined,
  });
  const j = await r.json();
  if (!r.ok) throw new Error(`stripe ${path}: ${(j.error && j.error.message) || r.status}`);
  return j;
}

// Monthly plan prices in pounds. Other countries pay the same, converted to
// their currency at today's rate, plus that country's card and conversion fees.
const BASE_GBP = { basic: 29, growth: 59, pro: 99 };
const EEA = [...EURO, 'SE', 'DK', 'NO', 'PL', 'CZ', 'HU', 'RO', 'BG', 'HR', 'IS', 'LI', 'CH', 'SK', 'SI', 'EE', 'LV', 'LT', 'CY', 'MT'];
const SYMBOL = { gbp: '£', eur: '€', usd: '$', cad: 'C$', aud: 'A$', nzd: 'NZ$', sgd: 'S$', inr: '₹', myr: 'RM', aed: 'AED ', lkr: 'Rs ', zar: 'R' };
const WHOLE = ['inr', 'lkr']; // charged in whole units
// Card fee (%), fixed fee (pounds) and currency conversion (%) by where the client is.
function feesFor(iso, currency) {
  const fx = currency === 'gbp' ? 0 : 2;
  if (iso === 'GB') return { card: 1.5, fixed: 0.20, fx };
  if (EEA.includes(iso)) return { card: 2.5, fixed: 0.20, fx };
  return { card: 3.25, fixed: 0.20, fx };
}
let fxCache = null;
async function gbpRates() {
  if (fxCache && fxCache.exp > Date.now()) return fxCache.rates;
  const j = await (await fetch('https://open.er-api.com/v6/latest/GBP', { signal: AbortSignal.timeout(8000) })).json();
  if (!j || !j.rates) throw new Error('no rates');
  fxCache = { rates: j.rates, exp: Date.now() + 6 * 3600 * 1000 };
  return j.rates;
}
const YEARLY_DISCOUNT = 0.15; // 15% off when paying for a year
const PLAN_FEATURES = {
  basic: { tag: 'For one local business getting started', items: [
    'Google Business Profile looked after, with weekly posts',
    'AI replies to every Google review',
    'Review QR card and one-tap review links',
    'Weekly Local SEO check with 10 keywords',
    'Listings check for your country',
    'Monthly PDF report and alerts',
  ] },
  growth: { tag: 'For busy businesses that want more customers', items: [
    'Everything in Basic',
    'Facebook and Instagram posts made and published for you',
    'Google Maps reach map with competitors (30 keywords)',
    'Website check with a simple fix list',
    'AI search visibility (ChatGPT, Gemini, Google AI)',
    'Customer list, offers and loyalty by WhatsApp',
    'Sales report from in-store and delivery apps',
  ] },
  pro: { tag: 'For multi-site businesses and fast growth', items: [
    'Everything in Growth',
    'AI PR: media list and ready-to-send pitches',
    'Competitor watch and instant alerts',
    'Search Console and Google Analytics reports',
    'Your own report templates and branding',
    'Use your own AI account (ChatGPT, Claude or Gemini)',
    'Priority WhatsApp support',
  ] },
};

async function planQuote(u, planIn, billing = 'month', forcePlan = false) {
  const plan = PLAN_NAMES[planIn] ? planIn : (PLAN_NAMES[u.plan] ? u.plan : 'basic');
  const iso = String(u.seoCountry || 'GB').toUpperCase();
  const book = (await db.collection('pricing').doc('plans').get()).data() || {};
  let baseGbp = typeof (book.base || {})[plan] === 'number' ? book.base[plan] : BASE_GBP[plan];
  // Price by service: if the owner set service prices, the client pays for the services they chose.
  const sp = book.services || {};
  const chosen = [...new Set(Array.isArray(u.services) ? u.services.map(String) : [])].filter((id) => typeof sp[id] === 'number' && sp[id] > 0);
  const items = chosen.length && !forcePlan ? chosen.map((id) => ({ id, gbp: sp[id] })) : null;
  if (items && !forcePlan) baseGbp = items.reduce((a, x) => a + x.gbp, 0);
  let currency = CURRENCY[iso] || (EURO.includes(iso) ? 'eur' : 'gbp');
  let rate = 1;
  if (currency !== 'gbp') {
    try { rate = (await gbpRates())[currency.toUpperCase()] || 0; } catch (_) { rate = 0; }
    if (!rate) { currency = 'gbp'; rate = 1; }
  }
  const own = ((book.countries || {})[iso] || {})[plan]; // a price the owner set by hand for this country
  const base = !items && typeof own === 'number' && currency !== 'gbp' ? own : baseGbp * rate;
  const f = feesFor(iso, currency);
  const pct = (f.card + f.fx) / 100;
  const year = billing === 'year';
  let total = (base + f.fixed * rate) / (1 - pct); // so the fees are covered in full
  if (year) total = total * 12 * (1 - YEARLY_DISCOUNT);
  total = WHOLE.includes(currency) ? Math.ceil(total) : Math.ceil(total * 100) / 100;
  const baseRaw = year ? base * 12 * (1 - YEARLY_DISCOUNT) : base;
  const baseShown = WHOLE.includes(currency) ? Math.round(baseRaw) : Math.round(baseRaw * 100) / 100;
  const monthlyTotal = (base + f.fixed * rate) / (1 - pct);
  const perMonth = year ? (WHOLE.includes(currency) ? Math.ceil(total / 12) : Math.ceil((total / 12) * 100) / 100) : total;
  const saving = year ? (WHOLE.includes(currency) ? Math.round(monthlyTotal * 12 - total) : Math.round((monthlyTotal * 12 - total) * 100) / 100) : 0;
  return {
    plan, planName: items ? `${items.length} service${items.length > 1 ? 's' : ''}` : `${PLAN_NAMES[plan]} plan`, currency,
    items: items ? items.map((x) => ({ id: x.id, price: WHOLE.includes(currency) ? Math.round(x.gbp * rate) : Math.round(x.gbp * rate * 100) / 100 })) : null, symbol: SYMBOL[currency] || `${currency.toUpperCase()} `,
    base: baseShown, fees: Math.round((total - baseShown) * 100) / 100, total, baseGbp,
    cardPct: f.card, fxPct: f.fx, billing: year ? 'year' : 'month', perMonth, saving,
    features: (PLAN_FEATURES[plan] || {}).items || [], tag: (PLAN_FEATURES[plan] || {}).tag || '',
  };
}

functions.http('payQuote', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  try { return res.json(await planQuote(x.u, x.b.plan, x.b.billing, x.b.forcePlan === true)); } catch (e) {
    console.error('payQuote', e.message);
    return res.status(500).json({ error: 'Could not work out the price.' });
  }
});

functions.http('payStart', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!paymentsLive) return res.status(503).json({ error: 'Plans open after launch. Everything is free for now.' });
  try {
    await secret('stripe-secret');
  } catch (_) {
    return res.status(503).json({ error: 'Card payment is not switched on yet. Please tap "Ask on WhatsApp".' });
  }
  try {
    const q = await planQuote(x.u, x.b.plan, x.b.billing, x.b.forcePlan === true);
    const unit = WHOLE.includes(q.currency) ? q.total * 100 : Math.round(q.total * 100);
    const s = await stripeApi('checkout/sessions', {
      mode: 'subscription',
      'line_items[0][quantity]': '1',
      'line_items[0][price_data][currency]': q.currency,
      'line_items[0][price_data][unit_amount]': String(unit),
      'line_items[0][price_data][recurring][interval]': q.billing,
      'line_items[0][price_data][product_data][name]': `Meghna Marketing: ${q.planName}${q.billing === 'year' ? ' (yearly, 15% off)' : ''}`,
      'line_items[0][price_data][product_data][description]': `${q.symbol}${q.base} + ${q.symbol}${q.fees} card and currency fees`,
      client_reference_id: x.ref.id,
      'metadata[uid]': x.ref.id, 'metadata[plan]': q.plan,
      'subscription_data[metadata][uid]': x.ref.id, 'subscription_data[metadata][plan]': q.plan,
      ...(x.u.email ? { customer_email: String(x.u.email) } : {}),
      success_url: `${APP_URL}?paid=1`, cancel_url: APP_URL,
    });
    return res.json({ url: s.url });
  } catch (e) {
    console.error('payStart', e.message);
    return res.status(500).json({ error: 'Could not open the payment page. Please try again.' });
  }
});

functions.http('stripeHook', async (req, res) => {
  aiUid = null;
  let whsec;
  try { whsec = await secret('stripe-webhook-secret'); } catch (_) { return res.status(503).send('not set up'); }
  const sig = String(req.get('stripe-signature') || '');
  const parts = Object.fromEntries(sig.split(',').map((p) => p.split('=')).filter((p) => p.length === 2).map(([k, v]) => [k, v]));
  const raw = req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body || {});
  const expect = require('crypto').createHmac('sha256', whsec).update(`${parts.t}.${raw}`).digest('hex');
  const v1s = sig.split(',').filter((p) => p.startsWith('v1=')).map((p) => p.slice(3));
  const fresh = Math.abs(Date.now() / 1000 - Number(parts.t || 0)) < 600;
  if (!fresh || !v1s.some((v) => v.length === expect.length && require('crypto').timingSafeEqual(Buffer.from(v), Buffer.from(expect)))) {
    return res.status(400).send('bad signature');
  }
  const ev = JSON.parse(raw);
  const o = (ev.data && ev.data.object) || {};
  try {
    if (ev.type === 'checkout.session.completed') {
      const uid = String(o.client_reference_id || (o.metadata || {}).uid || '');
      if (uid) {
        const ref = db.collection('users').doc(uid);
        const plan = PLAN_NAMES[(o.metadata || {}).plan] ? o.metadata.plan : undefined;
        await ref.set({ paid: true, stripeCustomer: String(o.customer || ''), stripeSub: String(o.subscription || ''), ...(plan ? { plan } : {}) }, { merge: true });
        await logActivity(ref, `Plan started by card${plan ? ` (${PLAN_NAMES[plan]})` : ''}.`);
        await addAlerts(ref, ['Thank you! Your plan is active and everything keeps running.'], 'payment');
      }
    } else if (ev.type === 'customer.subscription.deleted') {
      const q = await db.collection('users').where('stripeSub', '==', String(o.id || '')).limit(1).get();
      for (const d of q.docs) {
        await d.ref.set({ paid: false }, { merge: true });
        await logActivity(d.ref, 'Card plan cancelled.');
        await addAlerts(d.ref, ['Your plan has been cancelled. Start it again any time from My Services.'], 'payment');
      }
    } else if (ev.type === 'invoice.payment_failed') {
      const q = await db.collection('users').where('stripeSub', '==', String(o.subscription || '')).limit(1).get();
      for (const d of q.docs) await addAlerts(d.ref, ['Your monthly card payment did not go through. Please update your card from the email Stripe sent you.'], 'payment');
    }
    return res.json({ received: true });
  } catch (e) {
    console.error('stripeHook', e.message);
    return res.status(500).send('error');
  }
});

// ===================== Clients connect their own AI account =====================
functions.http('aiKeySave', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  const provider = String(x.b.provider || '');
  if (x.b.remove === true) {
    await db.collection('secure').doc(x.ref.id).set({ aiKey: admin.firestore.FieldValue.delete(), aiProvider: admin.firestore.FieldValue.delete() }, { merge: true });
    await x.ref.set({ aiOwn: admin.firestore.FieldValue.delete() }, { merge: true });
    delete aiKeyCache[`u:${x.ref.id}`];
    await logActivity(x.ref, 'Own AI account disconnected. Back to the app\'s AI.', x.c.email);
    return res.json({ ok: true });
  }
  if (planBlock(res, x, 'ownAi')) return;
  const key = String(x.b.key || '').trim();
  if (!AI_PROVIDERS[provider] || key.length < 20 || key.length > 300 || /\s/.test(key)) {
    return res.status(400).json({ error: 'Choose an AI and paste the full API key.' });
  }
  if (!(await underLimit(`aikey_${x.ref.id}`, 10))) return res.status(429).json({ error: 'Too many tries today. Please try tomorrow.' });
  try {
    const t = await callProvider(provider, key, 'Reply with the single word: ready', { maxTokens: 50, temperature: 0 });
    await db.collection('secure').doc(x.ref.id).set({ aiKey: key, aiProvider: provider }, { merge: true });
    await x.ref.set({ aiOwn: { provider, name: AI_PROVIDERS[provider], model: t.model, last4: key.slice(-4), at: admin.firestore.FieldValue.serverTimestamp() } }, { merge: true });
    delete aiKeyCache[`u:${x.ref.id}`];
    await logActivity(x.ref, `Own AI account connected: ${AI_PROVIDERS[provider]} (${t.model}).`, x.c.email);
    return res.json({ ok: true, model: t.model, name: AI_PROVIDERS[provider] });
  } catch (e) {
    console.error('aiKeySave', provider, e.message);
    return res.status(400).json({ error: `That key did not work: ${String(e.message).replace(/^(openai|anthropic|gemini-key|groq|mistral) \d+: /, '').slice(0, 160)}. Check it has API credit and try again.` });
  }
});

// Owner: which AI the app uses for everyone without their own key.
functions.http('aiEngineSet', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  let c;
  try { c = await caller(req); } catch (_) { return res.status(401).json({ error: 'Please sign in again.' }); }
  if ((await roleOf(c.email)) !== 'owner') return res.status(403).json({ error: 'Only the owner can change this.' });
  const provider = ['gemini', 'openai', 'anthropic', 'groq', 'mistral'].includes(String((req.body || {}).provider)) ? req.body.provider : 'gemini';
  let model = '';
  if (provider !== 'gemini') {
    try {
      const key = await secret(`${provider}-key`);
      model = (await callProvider(provider, key, 'Reply with the single word: ready', { maxTokens: 50, temperature: 0 })).model;
    } catch (e) {
      return res.status(400).json({ error: `Add the ${AI_PROVIDERS[provider]} key first (Cloud Shell: bash setup-ai-keys.sh). ${String(e.message).slice(0, 120)}` });
    }
  }
  await db.collection('pricing').doc('ai').set({ provider, model, by: c.email, at: admin.firestore.FieldValue.serverTimestamp() });
  aiSettingsCache = null;
  return res.json({ ok: true, provider, model });
});

// Public plan list for the website (no sign-in): prices in pounds, features, yearly discount.
functions.http('publicPlans', async (req, res) => {
  aiUid = null;
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Cache-Control', 'public, max-age=600');
  if (req.method === 'OPTIONS') return res.status(204).send('');
  try {
    const book = (await db.collection('pricing').doc('plans').get()).data() || {};
    const plans = ['basic', 'growth', 'pro'].map((p) => {
      const gbp = typeof (book.base || {})[p] === 'number' ? book.base[p] : BASE_GBP[p];
      return { id: p, name: PLAN_NAMES[p], tag: PLAN_FEATURES[p].tag, features: PLAN_FEATURES[p].items,
        month: gbp, yearPerMonth: Math.round(gbp * (1 - YEARLY_DISCOUNT) * 100) / 100, year: Math.round(gbp * 12 * (1 - YEARLY_DISCOUNT) * 100) / 100 };
    });
    return res.json({ currency: 'GBP', symbol: '£', trialDays: TRIAL_DAYS, yearlyDiscount: YEARLY_DISCOUNT, plans });
  } catch (e) {
    console.error('publicPlans', e.message);
    return res.status(500).json({ error: 'unavailable' });
  }
});

// Which business owns a free-website address. The /slugs registry decides;
// older sites without a registry entry are claimed by their only owner.
async function siteOwner(slug) {
  const reg = await db.collection('slugs').doc(slug).get();
  if (reg.exists) {
    const d = await db.collection('users').doc(String(reg.get('uid') || '')).get();
    return d.exists && (d.get('miniSite') || {}).slug === slug ? d : null;
  }
  const q = await db.collection('users').where('miniSite.slug', '==', slug).limit(2).get();
  if (q.size !== 1) {
    if (q.size > 1) console.error('slug used by more than one account', slug);
    return null;
  }
  await db.collection('slugs').doc(slug).create({ uid: q.docs[0].id, at: admin.firestore.FieldValue.serverTimestamp() }).catch(() => {});
  return q.docs[0];
}

// ===================== Free one-page website =====================
// Public data for meghna-marketing.web.app/site.html?s=<slug> (only what is on Google anyway).
functions.http('publicSite', async (req, res) => {
  aiUid = null;
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Cache-Control', 'public, max-age=300');
  if (req.method === 'OPTIONS') return res.status(204).send('');
  const slug = String(req.query.s || '').toLowerCase();
  if (!/^[a-z0-9-]{3,60}$/.test(slug)) return res.status(400).json({ error: 'bad' });
  try {
    const d = await siteOwner(slug);
    const u = d ? d.data() : null;
    if (!u || !u.miniSite || u.miniSite.on !== true || u.paused === true) return res.status(404).json({ error: 'not found' });
    const sd = u.seoData || {};
    const ms = u.miniSite;
    if (u.brandKit && /^[0-9A-Fa-f]{6}$/.test(String(u.brandKit.color || ''))) ms.color = u.brandKit.color;
    const nm = String(sd.name || u.seoBusiness || '');
    const ad = String(sd.address || u.seoArea || '');
    return res.json({
      name: nm, kind: String(sd.kind || u.businessType || ''), address: ad, phone: String(sd.phone || u.phone || ''),
      website: String(sd.website || ''), rating: sd.rating || null, reviews: sd.reviews || null,
      mapsUrl: `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${nm} ${ad}`)}`,
      about: String(ms.about || '').slice(0, 800), hours: String(ms.hours || '').slice(0, 400),
      whatsapp: String(ms.whatsapp || '').replace(/[^0-9]/g, ''), color: String(ms.color || '7A2E0E').replace(/[^0-9A-Fa-f]/g, '').slice(0, 6),
      photo: /^https:\/\//.test(String(ms.photo || '')) ? String(ms.photo) : '',
      offer: String(ms.offer || '').slice(0, 200), lang: String(u.contentLang || 'en'),
      menu: (Array.isArray(ms.menu) ? ms.menu : []).slice(0, 200).map((m) => ({
        name: String(m.name || '').slice(0, 80), price: typeof m.price === 'number' ? m.price : null,
        desc: String(m.desc || '').slice(0, 160), cat: String(m.cat || '').slice(0, 40),
      })).filter((m) => m.name),
      orders: ms.orders === true, booking: ms.booking === true, currency: String(ms.currency || '').slice(0, 6),
      vouchers: (Array.isArray(ms.vouchers) ? ms.vouchers : []).filter((v) => typeof v === 'number' && v > 0).slice(0, 6),
      logo: /^https:\/\//.test(String((u.brandKit || {}).logoUrl || '')) ? String(u.brandKit.logoUrl) : '',
      tagline: String((u.brandKit || {}).tagline || '').slice(0, 120),
      articles: await d.ref.collection('articles').where('status', '==', 'published').limit(30).get()
        .then((q) => q.docs.map((a) => ({ id: a.id, title: String(a.get('title') || ''), at: a.get('at') ? a.get('at').toMillis() : 0 }))
          .sort((x, y) => y.at - x.at).slice(0, 20)).catch(() => []),
      article: req.query.a ? await d.ref.collection('articles').doc(String(req.query.a).slice(0, 40)).get()
        .then((a) => (a.exists && a.get('status') === 'published' ? { title: String(a.get('title') || ''), body: String(a.get('body') || ''),
          meta: String(a.get('meta') || '') } : null)).catch(() => null) : null,
    });
  } catch (e) {
    console.error('publicSite', e.message);
    return res.status(500).json({ error: 'unavailable' });
  }
});

// ===================== Local agents =====================
// Public stats for one agent's referral code (counts only, no client details).
functions.http('agentStats', async (req, res) => {
  aiUid = null;
  res.set('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') return res.status(204).send('');
  const code = String(req.query.code || '').toUpperCase();
  if (!/^[A-Z0-9]{4,12}$/.test(code)) return res.status(400).json({ error: 'bad' });
  try {
    const a = await db.collection('agents').doc(code).get();
    if (!a.exists || a.get('active') === false) return res.status(404).json({ error: 'not found' });
    const q = await db.collection('users').where('referredBy', '==', code).get();
    const paid = q.docs.filter((d) => d.get('paid') === true).length;
    return res.json({ name: String(a.get('name') || ''), signups: q.size, paying: paid, commission: a.get('commission') || 0 });
  } catch (e) {
    console.error('agentStats', e.message);
    return res.status(500).json({ error: 'unavailable' });
  }
});

// ===================== AI assistant in the app =====================
// The client asks in their own words; the answer uses their real results.
async function assistantContext(ref, u) {
  const d = u.seoData || {};
  const seo = {};
  for (const k of ['name', 'kind', 'address', 'rating', 'reviews', 'mapScore', 'profileScore', 'website', 'keywordRanks', 'alerts', 'tips', 'competitors']) {
    if (d[k] !== undefined) seo[k] = d[k];
  }
  if (Array.isArray(seo.competitors)) seo.competitors = seo.competitors.slice(0, 6).map((c) => ({ name: c.name, rating: c.rating, reviews: c.reviews, top3Spots: c.spots, you: c.you }));
  const month = new Date().toISOString().slice(0, 7);
  const [sum, alerts, posts] = await Promise.all([
    monthSummary(ref, u, month).catch(() => null),
    ref.collection('alerts').orderBy('at', 'desc').limit(6).get().then((q) => q.docs.map((x) => x.get('text'))).catch(() => []),
    ref.collection('posts').where('date', '>=', new Date().toISOString().slice(0, 10)).limit(8).get()
      .then((q) => q.docs.map((x) => ({ date: x.get('date'), topic: x.get('topic'), status: x.get('status') }))).catch(() => []),
  ]);
  const ctx = {
    business: u.seoBusiness || u.name, area: u.seoArea, type: u.businessType, country: u.seoCountry,
    services: u.services, keywords: u.seoKeywordList, localSeo: seo, thisMonth: sum,
    websiteCheck: u.siteAudit ? { score: u.siteAudit.score, toFix: (u.siteAudit.checks || []).filter((c) => !c.ok).map((c) => c.name) } : null,
    listings: u.listingsScan || null, aiPr: u.prData ? { mentions: (u.prData.mentions || []).length } : null,
    recentAlerts: alerts, upcomingPosts: posts,
  };
  return JSON.stringify(ctx).slice(0, 9000);
}

functions.http('assistant', async (req, res) => {
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`asst_${x.ref.id}`, 60))) return res.status(429).json({ error: 'That is a lot of questions today. Please ask again tomorrow.' });
  const msgs = (Array.isArray(x.b.messages) ? x.b.messages : []).slice(-12)
    .map((m) => ({ role: m.role === 'ai' ? 'Assistant' : 'Owner', text: String(m.text || '').slice(0, 1500) }))
    .filter((m) => m.text);
  if (!msgs.length || msgs[msgs.length - 1].role !== 'Owner') return res.status(400).json({ error: 'Ask a question.' });
  try {
    const ctx = await assistantContext(x.ref, x.u);
    const prompt = 'You are the friendly marketing assistant inside the Meghna Marketing app, helping a local business owner. ' +
      'Answer in the same language the owner writes in. Be short, clear and practical: plain words, no jargon, ' +
      'small steps they can do today. Use only the facts in the data below; if something is not there, say so and suggest how to find out. ' +
      'You can write posts, captions, review replies, offers, WhatsApp messages and ideas when asked. Never invent numbers.\n\n' +
      `Business data (JSON):\n${ctx}\n\nConversation:\n${msgs.map((m) => `${m.role}: ${m.text}`).join('\n')}\nAssistant:`;
    const { text } = await gemini(prompt, { temperature: 0.6, maxTokens: 1500 });
    return res.json({ reply: text.replace(/^Assistant:\s*/i, '') });
  } catch (e) {
    console.error('assistant', e.message);
    return res.status(500).json({ error: 'The assistant could not answer right now. Please try again.' });
  }
});

// ===================== Read a menu from a photo =====================
functions.http('menuRead', async (req, res) => {
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  const img = String(x.b.image || '');
  const mime = /^image\/(jpeg|png|webp)$/.test(String(x.b.mime || '')) ? x.b.mime : 'image/jpeg';
  if (img.length < 1000 || img.length > 6000000 || !/^[A-Za-z0-9+/=]+$/.test(img.slice(0, 200))) return res.status(400).json({ error: 'Please choose a clear photo of the menu.' });
  if (!(await underLimit(`menu_${x.ref.id}`, 15))) return res.status(429).json({ error: 'Please try again tomorrow.' });
  try {
    const url = `https://aiplatform.googleapis.com/v1/projects/${cachedProject || (await token(), cachedProject)}/locations/global/publishers/google/models/${AI_MODEL}:generateContent`;
    const prompt = 'Read this menu or price list photo. List every item with its price. ' +
      'Reply with a JSON array only: [{"name":"...","price":12.5,"desc":"short description or empty","cat":"section name or empty"}]. ' +
      'price is a number without currency symbols, or null if not shown. Keep names exactly as written.';
    const r = await fetch(url, {
      method: 'POST',
      headers: { Authorization: `Bearer ${await token()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ contents: [{ role: 'user', parts: [{ inlineData: { mimeType: mime, data: img } }, { text: prompt }] }],
        generationConfig: { temperature: 0.1, maxOutputTokens: 8192, responseMimeType: 'application/json' } }),
    });
    if (!r.ok) throw new Error(`AI ${r.status}: ${(await r.text()).slice(0, 200)}`);
    const j = await r.json();
    const text = ((((j.candidates || [])[0] || {}).content || {}).parts || []).map((q) => q.text || '').join('');
    const items = jsonList(text).filter((m) => m && m.name).slice(0, 200).map((m) => ({
      name: String(m.name).slice(0, 80), price: typeof m.price === 'number' ? m.price : (parseFloat(m.price) || null),
      desc: String(m.desc || '').slice(0, 160), cat: String(m.cat || '').slice(0, 40),
    }));
    return res.json({ items });
  } catch (e) {
    console.error('menuRead', e.message);
    return res.status(500).json({ error: 'Could not read that photo. Try a brighter, straight-on photo.' });
  }
});

// ===================== Poster words =====================
functions.http('posterText', async (req, res) => {
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`poster_${x.ref.id}`, 40))) return res.status(429).json({ error: 'Please try again tomorrow.' });
  const about = String(x.b.about || '').slice(0, 300);
  try {
    const { text } = await gemini(`Write words for a social media poster for ${x.u.seoBusiness || 'a local business'} (${x.u.businessType || 'local business'}). ` +
      `It is about: ${about || 'a special offer this week'}. ` +
      'Reply with JSON only: {"headline":"max 5 words, punchy","sub":"max 12 words","cta":"max 4 words, e.g. Order now"}.', { temperature: 0.9, maxTokens: 300, json: true });
    const m = text.match(/\{[\s\S]*\}/);
    const o = m ? JSON.parse(m[0]) : {};
    return res.json({ headline: String(o.headline || '').slice(0, 60), sub: String(o.sub || '').slice(0, 120), cta: String(o.cta || '').slice(0, 40) });
  } catch (e) {
    console.error('posterText', e.message);
    return res.status(500).json({ error: 'Could not write poster words right now.' });
  }
});

// ===================== Leads from the free website =====================
// Orders, bookings and voucher requests sent from site.html are saved as leads.
functions.http('siteLead', async (req, res) => {
  aiUid = null;
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const b = req.body || {};
  const slug = String(b.s || '').toLowerCase();
  const kind = ['order', 'booking', 'voucher', 'contact'].includes(b.kind) ? b.kind : 'contact';
  if (!/^[a-z0-9-]{3,60}$/.test(slug)) return res.status(400).json({ error: 'bad' });
  const ip = String(req.get('x-forwarded-for') || req.ip || '').split(',')[0].trim();
  if (!(await underLimit(`lead_${ip}`, 20))) return res.status(429).json({ error: 'busy' });
  try {
    const d = await siteOwner(slug);
    if (!d || !(d.get('miniSite') || {}).on) return res.status(404).json({ error: 'not found' });
    if (!(await underLimit(`leads_${d.id}`, 300))) return res.status(429).json({ error: 'busy' });
    const value = typeof b.value === 'number' && b.value >= 0 && b.value < 1e7 ? Math.round(b.value * 100) / 100 : null;
    await d.ref.collection('leads').add({
      name: String(b.name || '').slice(0, 80), phone: String(b.phone || '').slice(0, 30),
      source: 'website', kind, note: String(b.note || '').slice(0, 1000), value,
      stage: 'new', at: admin.firestore.FieldValue.serverTimestamp(), updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    const label = { order: 'order', booking: 'table booking', voucher: 'gift voucher request', contact: 'enquiry' }[kind];
    await addAlerts(d.ref, [`New ${label} from your website${b.name ? ` (${String(b.name).slice(0, 40)})` : ''}. Open Enquiries.`], 'info');
    return res.json({ ok: true });
  } catch (e) {
    console.error('siteLead', e.message);
    return res.status(500).json({ error: 'unavailable' });
  }
});

// ===================== Real results (case studies) =====================
// Public before/after numbers for clients the owner marked as a case study
// (only with the client's OK). Numbers come straight from the weekly checks.
functions.http('publicCases', async (req, res) => {
  aiUid = null;
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Cache-Control', 'public, max-age=1800');
  if (req.method === 'OPTIONS') return res.status(204).send('');
  try {
    const q = await db.collection('users').where('caseStudy.on', '==', true).limit(6).get();
    const out = [];
    for (const d of q.docs) {
      const u = d.data();
      if (u.paused === true) continue;
      const [a, b] = await Promise.all([
        d.ref.collection('seoHistory').orderBy('at').limit(1).get(),
        d.ref.collection('seoHistory').orderBy('at', 'desc').limit(1).get(),
      ]);
      const first = a.docs[0] && a.docs[0].data(), last = b.docs[0] && b.docs[0].data();
      if (!first || !last || !first.at || !last.at) continue;
      const days = Math.round((last.at.toDate() - first.at.toDate()) / 86400000);
      if (days < 14) continue;
      const pick = (h) => ({
        mapScore: h.mapScore ?? null, profileScore: h.profileScore ?? null,
        top3: h.top3 ?? null, top10: h.top10 ?? null, total: h.total ?? null,
        rating: h.rating ?? null, reviews: h.reviews ?? null,
      });
      const sd = u.seoData || {};
      out.push({
        name: String(sd.name || u.seoBusiness || '').slice(0, 80),
        kind: String(sd.kind || u.businessType || '').slice(0, 60),
        area: String(u.seoArea || '').split(',')[0].slice(0, 60),
        since: first.at.toDate().toISOString().slice(0, 10),
        latest: last.at.toDate().toISOString().slice(0, 10),
        days, before: pick(first), now: pick(last),
        site: u.siteAudit && typeof u.siteAudit.score === 'number' ? u.siteAudit.score : null,
        quote: String((u.caseStudy || {}).quote || '').slice(0, 300),
      });
    }
    return res.json({ cases: out });
  } catch (e) {
    console.error('publicCases', e.message);
    return res.json({ cases: [] });
  }
});

// ===================== Company lead finder =====================
// Finds nearby organisations that could book team dinners, parties or catering,
// with only the contact details shown on public pages, and saves them as enquiries.
const FINDER_TYPES = {
  offices: 'offices and companies (law firms, accountants, agencies, tech and media companies)',
  schools: 'schools, colleges and universities (staff, parents’ associations)',
  medical: 'hospitals, clinics, dental and GP practices',
  property: 'estate agents and property companies',
  venues: 'theatres, studios, gyms, hotels and event venues',
  community: 'temples, churches, mosques, community and cultural groups, charities',
};
const ROLE_MAIL = /^(info|office|hello|enquiries|enquiry|contact|admin|reception|events|bookings|booking|mail|team|general|studio|sales|lettings|accounts|hr|catering|frontdesk|marketing|pca|[a-z]{0,12}(office|events|enquiries|info|admin))@/i;
functions.http('findLeads', async (req, res) => {
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (planBlock(res, x, 'customers')) return;
  if (!(await underLimit(`finder_${x.ref.id}`, 6))) return res.status(429).json({ error: 'You can search 6 times a day. Please try tomorrow.' });
  const kind = FINDER_TYPES[x.b.kind] ? x.b.kind : 'offices';
  const d = x.u.seoData || {};
  const near = String(x.b.area || d.address || x.u.seoArea || '').trim().slice(0, 160);
  if (!near) return res.status(400).json({ error: 'Add your address in Local SEO first, or type an area.' });
  const miles = Math.max(0.5, Math.min(5, Number(x.b.miles) || 1.5));
  const biz = String(x.u.seoBusiness || d.name || 'our business').slice(0, 80);
  const prompt = `Search the web and list up to 20 real ${FINDER_TYPES[kind]} within about ${miles} miles of ${near}. ` +
    `They are possible customers for team meals, parties and catering from ${biz} (${x.u.businessType || 'a local business'}). ` +
    'For each, give ONLY details you saw on a public web page (their own site, a register, a directory). ' +
    'Never guess or build an email address; leave it empty if you did not see it written. Prefer general addresses like info@ or office@. ' +
    'Reply with a JSON array only, no other text: ' +
    '[{"name":"","type":"","address":"","phone":"","email":"","website":"","why":"one short reason they could book, e.g. 200 staff, 5 minutes walk"}]';
  try {
    const { text } = await geminiCore(prompt, { search: true, temperature: 0.2, maxTokens: 6000 });
    const m = text.match(/\[[\s\S]*\]/);
    let rows = [];
    try { rows = m ? JSON.parse(m[0]) : []; } catch (_) { rows = []; }
    if (!Array.isArray(rows) || !rows.length) return res.json({ ok: true, added: 0, found: 0 });
    const have = new Set((await x.ref.collection('leads').limit(1000).get()).docs.map((l) => String(l.get('name') || '').trim().toLowerCase()));
    const s = (v, n) => String(v || '').replace(/\s+/g, ' ').trim().slice(0, n);
    let added = 0, withEmail = 0;
    const batch = db.batch();
    for (const r of rows.slice(0, 25)) {
      const name = s(r.name, 80);
      if (!name || have.has(name.toLowerCase())) continue;
      have.add(name.toLowerCase());
      let email = s(r.email, 120).toLowerCase();
      // Only general role addresses; never a named person's mailbox.
      if (!/^[^\s@]+@[^\s@]+\.[a-z]{2,}$/.test(email) || !ROLE_MAIL.test(email)) email = '';
      let web = s(r.website, 200);
      if (web && !/^https?:\/\//i.test(web)) web = `https://${web}`;
      if (email) withEmail++;
      batch.set(x.ref.collection('leads').doc(), {
        name, phone: s(r.phone, 30), email, web, address: s(r.address, 160), why: s(r.why, 200),
        source: 'finder', kind: kind, note: s(r.type, 100), value: null, stage: 'new',
        at: admin.firestore.FieldValue.serverTimestamp(), updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      added++;
    }
    if (added) await batch.commit();
    await logActivity(x.ref, `Lead finder: ${added} new ${kind} near ${near.split(',')[0]} (${withEmail} with email).`);
    return res.json({ ok: true, added, found: rows.length, withEmail });
  } catch (e) {
    console.error('findLeads', e.message);
    return res.status(500).json({ error: 'Could not search right now. Please try again later.' });
  }
});

// ===================== Articles for the website (local SEO) =====================
async function writeArticle(ref, u, topicIn) {
  const kws = (Array.isArray(u.seoKeywordList) && u.seoKeywordList.length ? u.seoKeywordList : String(u.seoKeywords || '').split(','))
    .map((k) => String(k).trim()).filter(Boolean);
  const done = (await ref.collection('articles').limit(60).get()).docs.map((a) => String(a.get('keyword') || '').toLowerCase());
  const keyword = String(topicIn || '').trim() || kws.find((k) => !done.includes(k.toLowerCase())) || kws[0] || `${u.businessType || 'local business'} ${u.seoArea || ''}`;
  const biz = u.seoBusiness || u.name || 'our business';
  const prompt = `Write a helpful local article for the website of ${biz}, a ${u.businessType || 'local business'} in ${u.seoArea || 'the area'}. ` +
    `Main search phrase: "${keyword}". Aim to help a local person deciding where to go, not to stuff keywords. ` +
    'Use real-sounding, honest advice; never invent awards, prices, reviews or facts about the business. ' +
    'Length about 600 words. Format in simple Markdown: a # title, short paragraphs, 2-4 ## subheadings, one bullet list, ' +
    'and end with a short call to visit or contact the business. ' +
    'Reply with JSON only: {"title":"...","meta":"search description under 155 characters","body":"the markdown"}';
  const { text } = await gemini(prompt, { temperature: 0.7, maxTokens: 4096, json: true });
  const m = text.match(/\{[\s\S]*\}/);
  const o = m ? JSON.parse(m[0]) : {};
  if (!o.body) throw new Error('no article');
  const doc = await ref.collection('articles').add({
    title: String(o.title || keyword).slice(0, 140), meta: String(o.meta || '').slice(0, 160),
    body: String(o.body).slice(0, 20000), keyword: String(keyword).slice(0, 100),
    status: 'draft', at: admin.firestore.FieldValue.serverTimestamp(),
  });
  return { id: doc.id, title: String(o.title || keyword) };
}

functions.http('blogWrite', async (req, res) => {
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (!(await underLimit(`blog_${x.ref.id}`, 6))) return res.status(429).json({ error: 'You can write 6 articles a day. Please try tomorrow.' });
  try {
    const r = await writeArticle(x.ref, x.u, String(x.b.topic || '').slice(0, 120));
    await logActivity(x.ref, `Article written: ${r.title}.`, x.c.email);
    return res.json({ ok: true, ...r });
  } catch (e) {
    console.error('blogWrite', e.message);
    return res.status(500).json({ error: 'Could not write the article right now. Please try again.' });
  }
});

// ===========================================================================
// Proof of results: tracked links. Each post, ad, QR or message gets its own
// short link, so we can show which channel brings clicks to orders/bookings.
// POST trackLink { uid, label, channel, target } -> { code, url }
// GET  go?c=<code> -> counts the click and sends the person on.
// ===========================================================================
const GO_URL = 'https://europe-west2-meghna-marketing.cloudfunctions.net/go';
const LINK_CHANNELS = ['instagram', 'facebook', 'tiktok', 'google', 'whatsapp', 'email', 'sms', 'qr', 'flyer', 'ads', 'website', 'other'];

functions.http('trackLink', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  const target = cleanUrl(x.b.target);
  if (!target) return res.status(400).json({ error: 'Paste the full web address, starting with https://' });
  if (!(await underLimit(`lnk_${x.ref.id}`, 50))) return res.status(429).json({ error: 'You can make 50 links a day.' });
  const label = String(x.b.label || 'Link').trim().slice(0, 80) || 'Link';
  const channel = LINK_CHANNELS.includes(String(x.b.channel)) ? String(x.b.channel) : 'other';
  let code = '';
  for (let i = 0; i < 5 && !code; i++) {
    const c = Math.random().toString(36).slice(2, 9);
    if (!(await db.collection('links').doc(c).get()).exists) code = c;
  }
  if (!code) return res.status(500).json({ error: 'Please try again.' });
  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('links').doc(code).set({ uid: x.ref.id, target, label, channel, clicks: 0, createdAt: now });
  await x.ref.collection('links').doc(code).set({ target, label, channel, clicks: 0, createdAt: now });
  await logActivity(x.ref, `Tracked link made: ${label} (${channel}).`);
  return res.json({ ok: true, code, url: `${GO_URL}?c=${code}` });
});

functions.http('go', async (req, res) => {
  const code = String(req.query.c || '').replace(/[^a-z0-9]/gi, '').slice(0, 12);
  let d = null;
  try { d = code ? await db.collection('links').doc(code).get() : null; } catch (_) { d = null; }
  if (!d || !d.exists) return res.redirect(302, 'https://meghna-marketing.web.app/');
  const L = d.data();
  const ua = String(req.get('user-agent') || '');
  // Link previews and bots don't count as people.
  if (ua && !/bot|crawl|spider|preview|facebookexternalhit|slack|telegram|discord|headless/i.test(ua)) {
    const day = new Date().toISOString().slice(0, 10);
    const inc = admin.firestore.FieldValue.increment(1);
    const uref = db.collection('users').doc(L.uid);
    await Promise.all([
      d.ref.update({ clicks: inc }),
      uref.collection('links').doc(code).set({ clicks: inc, lastClick: admin.firestore.FieldValue.serverTimestamp() }, { merge: true }),
      uref.collection('linkDays').doc(day).set({ date: day, total: inc, [L.channel || 'other']: inc }, { merge: true }),
    ]).catch((e) => console.error('go count', e.message));
  }
  res.set('Cache-Control', 'no-store');
  return res.redirect(302, L.target);
});

// ===========================================================================
// AI search fix pack: what to add so ChatGPT, Gemini and Google AI Mode can
// find and recommend the business. FAQs, website code (schema), llms.txt and
// the "best of" pages AI tools quote for this area.
// POST aiSearchFix { uid } -> saves users/{uid}.aiFix
// ===========================================================================
functions.http('aiSearchFix', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  if (planBlock(res, x, 'aiSearch')) return;
  const { biz, area, type } = bizInfo(x.u);
  if (!area) return res.status(400).json({ error: 'Add the business area in Local SEO first.' });
  if (!(await underLimit(`aif_${x.ref.id}`, 3))) return res.status(429).json({ error: 'You can make this 3 times a day. Please try tomorrow.' });
  const d = x.u.seoData || {};
  const phone = String(x.u.bizPhone || d.phone || x.u.phone || '');
  const facts = [
    `Business: ${biz}`, `Type: ${type}`, `Area: ${area}`,
    d.address ? `Address: ${d.address}` : '', phone ? `Phone: ${phone}` : '',
    d.website ? `Website: ${d.website}` : '', (d.hours || []).length ? `Hours: ${d.hours.join('; ')}` : '',
    d.about ? `About: ${d.about}` : '',
  ].filter(Boolean).join('\n');
  try {
    const cited = aiCitedSites(x.u).map((s) => s.site);
    const [faqR, tgtR] = await Promise.all([
      gemini(`Use Google Search to learn about this business, then write 8 short FAQ questions and answers that customers ask AI tools before choosing a ${type} in ${area}.\n${facts}\n` +
        'Answers must be true for this business (use only facts you found or were given; if unsure, keep the answer general and honest). Each answer 1-3 sentences and mention the business name or area where natural.\n' +
        'Reply with a JSON array only: [{"q":"...","a":"..."}]', { search: true, temperature: 0.3, maxTokens: 4096 }),
      gemini(`Use Google Search to find up to 8 real web pages that rank or are quoted by AI tools for "best ${type} in ${area}" or "${type} near ${area}" (guides, "best of" lists, local blogs, directories).` +
        (cited.length ? ` AI tools already quote these sites for this area: ${cited.join(', ')}.` : '') +
        ` Say whether ${biz} is already on each page, and one line on how a business can get included (submit form, contact the writer, claim listing).\n` +
        'Reply with a JSON array only: [{"title":"...","url":"https://...","listed":false,"how":"..."}]', { search: true, temperature: 0.2, maxTokens: 4096 }),
    ]);
    const faqs = jsonList(faqR.text).filter((f) => f && f.q && f.a).slice(0, 10)
      .map((f) => ({ q: String(f.q).slice(0, 200), a: String(f.a).slice(0, 600) }));
    const targets = jsonList(tgtR.text).filter((t) => t && cleanUrl(t.url)).slice(0, 8)
      .map((t) => ({ title: String(t.title || t.url).slice(0, 120), url: cleanUrl(t.url), listed: t.listed === true, how: String(t.how || '').slice(0, 200) }));
    const food = /restaurant|takeaway|cafe|food|bar|pub|bakery/i.test(type);
    const ld = {
      '@context': 'https://schema.org', '@type': food ? 'Restaurant' : 'LocalBusiness', name: biz,
      ...(d.address ? { address: d.address } : {}), ...(phone ? { telephone: phone } : {}), ...(d.website ? { url: d.website } : {}),
      ...(d.about ? { description: d.about } : {}), ...((d.hours || []).length ? { openingHours: d.hours } : {}),
      ...(d.placeId ? { hasMap: `https://www.google.com/maps/place/?q=place_id:${d.placeId}` } : {}),
      ...(d.rating && d.reviews ? { aggregateRating: { '@type': 'AggregateRating', ratingValue: d.rating, reviewCount: d.reviews } } : {}),
    };
    const faqLd = faqs.length ? { '@context': 'https://schema.org', '@type': 'FAQPage', mainEntity: faqs.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: f.a } })) } : null;
    const schema = `<script type="application/ld+json">\n${JSON.stringify(ld, null, 2)}\n</script>` +
      (faqLd ? `\n<script type="application/ld+json">\n${JSON.stringify(faqLd, null, 2)}\n</script>` : '');
    const llms = [`# ${biz}`, '', `> ${d.about || `${type} in ${area}`}`, '', '## Key facts', ...facts.split('\n').map((l) => `- ${l}`), '',
      '## Questions customers ask', ...faqs.map((f) => `- **${f.q}** ${f.a}`)].join('\n');
    const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
    const html = '<section id="faq">\n<h2>Frequently asked questions</h2>\n' +
      faqs.map((f) => `<h3>${esc(f.q)}</h3>\n<p>${esc(f.a)}</p>`).join('\n') + '\n</section>';
    await x.ref.set({ aiFix: { at: admin.firestore.FieldValue.serverTimestamp(), faqs, targets, schema, llms, html } }, { merge: true });
    await logActivity(x.ref, `AI search fix pack made: ${faqs.length} FAQs, ${targets.length} "best of" pages.`);
    return res.json({ ok: true, faqs: faqs.length, targets: targets.length });
  } catch (e) {
    console.error('aiSearchFix', e.message);
    return res.status(500).json({ error: 'Could not make the fix pack right now. Please try again later.' });
  }
});


// ===================== Client tool keys (Square, SumUp, Mailchimp, Klaviyo, Brevo) =====================
// The client pastes the key in the app. It is tested, then kept in secure/{uid} (server only).
// The user doc only shows the tool name, last 4 characters and the last sync.
const TOOL_KEYS = {
  square: 'Square', sumup: 'SumUp', mailchimp: 'Mailchimp', klaviyo: 'Klaviyo', brevo: 'Brevo',
};
const SALES_TOOLS = ['square', 'sumup'];

async function toolFetch(url, opt = {}) {
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), 30000);
  try {
    const r = await fetch(url, { ...opt, signal: ctl.signal });
    const txt = await r.text();
    let j = {};
    try { j = txt ? JSON.parse(txt) : {}; } catch (_) { j = { raw: txt.slice(0, 200) }; }
    if (!r.ok) {
      const msg = (j.errors && j.errors[0] && (j.errors[0].detail || j.errors[0].message)) || j.detail || j.message || j.error_message || j.title || `error ${r.status}`;
      throw new Error(`${r.status}: ${String(msg).slice(0, 160)}`);
    }
    return j;
  } finally { clearTimeout(t); }
}

function dayIn(tz, d) {
  try { return new Date(d).toLocaleDateString('en-CA', { timeZone: tz || 'Europe/London' }); } catch (_) { return new Date(d).toISOString().slice(0, 10); }
}

const SQ_HEAD = (k) => ({ Authorization: `Bearer ${k}`, 'Square-Version': '2024-10-17', 'Content-Type': 'application/json' });
const MC_DC = (k) => (String(k).split('-')[1] || '').replace(/[^a-z0-9]/g, '');
const MC_HEAD = (k) => ({ Authorization: `Basic ${Buffer.from(`app:${k}`).toString('base64')}` });
const KL_HEAD = (k) => ({ Authorization: `Klaviyo-API-Key ${k}`, revision: '2024-10-15', accept: 'application/json' });

// Returns { name } if the key works.
async function toolTest(tool, key) {
  if (tool === 'square') {
    const j = await toolFetch('https://connect.squareup.com/v2/locations', { headers: SQ_HEAD(key) });
    const locs = (j.locations || []).filter((l) => l.status === 'ACTIVE');
    if (!locs.length) throw new Error('No active Square location on this account.');
    return { name: locs.map((l) => l.name).slice(0, 3).join(', ') };
  }
  if (tool === 'sumup') {
    const j = await toolFetch('https://api.sumup.com/v0.1/me', { headers: { Authorization: `Bearer ${key}` } });
    return { name: (j.merchant_profile && j.merchant_profile.company_name) || 'SumUp account' };
  }
  if (tool === 'mailchimp') {
    if (!MC_DC(key)) throw new Error('A Mailchimp key ends with -us1, -us21 or similar. Copy the whole key.');
    const j = await toolFetch(`https://${MC_DC(key)}.api.mailchimp.com/3.0/`, { headers: MC_HEAD(key) });
    return { name: j.account_name || 'Mailchimp account' };
  }
  if (tool === 'klaviyo') {
    await toolFetch('https://a.klaviyo.com/api/lists/?page[size]=1', { headers: KL_HEAD(key) });
    return { name: 'Klaviyo account' };
  }
  if (tool === 'brevo') {
    const j = await toolFetch('https://api.brevo.com/v3/account', { headers: { 'api-key': key, accept: 'application/json' } });
    return { name: j.companyName || 'Brevo account' };
  }
  throw new Error('Unknown tool.');
}

// Sales per day for the last `days` days -> { days: { 'yyyy-mm-dd': { sales, orders } }, currency }.
async function toolSales(tool, key, days, tz) {
  const out = {};
  const add = (date, amount) => {
    const o = out[date] || (out[date] = { sales: 0, orders: 0 });
    o.sales += amount; if (amount >= 0) o.orders += 1;
  };
  const start = new Date(Date.now() - days * 86400000).toISOString();
  const end = new Date().toISOString();
  let currency = '';
  if (tool === 'square') {
    const locs = ((await toolFetch('https://connect.squareup.com/v2/locations', { headers: SQ_HEAD(key) })).locations || [])
      .filter((l) => l.status === 'ACTIVE').slice(0, 10);
    const ltz = (locs[0] && locs[0].timezone) || tz;
    let cursor;
    for (let page = 0; page < 40; page++) {
      const j = await toolFetch('https://connect.squareup.com/v2/orders/search', {
        method: 'POST', headers: SQ_HEAD(key),
        body: JSON.stringify({
          location_ids: locs.map((l) => l.id), limit: 500, cursor,
          query: { filter: { state_filter: { states: ['COMPLETED'] }, date_time_filter: { closed_at: { start_at: start, end_at: end } } }, sort: { sort_field: 'CLOSED_AT' } },
        }),
      });
      for (const o of j.orders || []) {
        const m = o.total_money || {};
        currency = currency || m.currency || '';
        add(dayIn(ltz, o.closed_at), (m.amount || 0) / 100);
      }
      cursor = j.cursor;
      if (!cursor) break;
    }
  } else if (tool === 'sumup') {
    const base = 'https://api.sumup.com/v0.1/me/transactions/history';
    let url = `${base}?limit=100&order=descending&statuses[]=SUCCESSFUL&oldest_time=${encodeURIComponent(start)}&newest_time=${encodeURIComponent(end)}`;
    for (let page = 0; page < 40 && url; page++) {
      const j = await toolFetch(url, { headers: { Authorization: `Bearer ${key}` } });
      for (const t of j.items || []) {
        currency = currency || t.currency || '';
        const amt = Number(t.amount) || 0;
        add(dayIn(tz, t.timestamp), t.type === 'REFUND' ? -amt : amt);
      }
      const next = (j.links || []).find((l) => l.rel === 'next');
      url = next && next.href ? `${base}?${String(next.href).split('?')[1] || ''}` : '';
    }
  }
  return { days: out, currency };
}

async function toolListSize(tool, key) {
  if (tool === 'mailchimp') {
    const j = await toolFetch(`https://${MC_DC(key)}.api.mailchimp.com/3.0/lists?count=20&fields=lists.stats.member_count`, { headers: MC_HEAD(key) });
    return (j.lists || []).reduce((n, l) => n + ((l.stats && l.stats.member_count) || 0), 0);
  }
  if (tool === 'klaviyo') {
    const lists = ((await toolFetch('https://a.klaviyo.com/api/lists/?page[size]=10', { headers: KL_HEAD(key) })).data || []).slice(0, 5);
    let n = 0;
    for (const l of lists) {
      const j = await toolFetch(`https://a.klaviyo.com/api/lists/${l.id}/?additional-fields[list]=profile_count`, { headers: KL_HEAD(key) });
      n = Math.max(n, (j.data && j.data.attributes && j.data.attributes.profile_count) || 0);
    }
    return n;
  }
  if (tool === 'brevo') {
    const j = await toolFetch('https://api.brevo.com/v3/contacts?limit=1', { headers: { 'api-key': key, accept: 'application/json' } });
    return j.count || 0;
  }
  return 0;
}

// Pull fresh numbers for one client and one tool. Returns a short summary.
async function toolSync(uid, tool, key, days) {
  const ref = db.collection('users').doc(uid);
  const u = (await ref.get()).data() || {};
  const now = admin.firestore.FieldValue.serverTimestamp();
  try {
    let summary = '';
    if (SALES_TOOLS.includes(tool)) {
      const { days: d, currency } = await toolSales(tool, key, days, u.timezone);
      const b = db.batch();
      let total = 0;
      for (const [date, v] of Object.entries(d)) {
        total += v.sales;
        b.set(ref.collection('salesDays').doc(`${tool}_${date}`), { date, source: tool, sales: Math.round(v.sales * 100) / 100, orders: v.orders, currency, at: now });
      }
      await b.commit();
      summary = `${Object.keys(d).length} days of sales, ${currency} ${total.toFixed(2)}`;
    } else {
      const count = await toolListSize(tool, key);
      await ref.set({ emailList: { source: tool, count, at: now } }, { merge: true });
      summary = `${count} people on the email list`;
    }
    await ref.set({ tools: { [tool]: { ok: true, error: admin.firestore.FieldValue.delete(), lastSync: now, summary } } }, { merge: true });
    return summary;
  } catch (e) {
    console.error('toolSync', tool, e.message);
    await ref.set({ tools: { [tool]: { ok: false, error: String(e.message).slice(0, 200), lastSync: now } } }, { merge: true });
    throw e;
  }
}

// Client: save + test a key, sync now, or remove it.
functions.http('toolKeySave', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  const x = await clientFor(req, res);
  if (!x) return;
  const tool = String(x.b.tool || '');
  if (!TOOL_KEYS[tool]) return res.status(400).json({ error: 'Choose a tool.' });
  const sref = db.collection('secure').doc(x.ref.id);
  if (x.b.remove === true) {
    await sref.set({ tools: { [tool]: admin.firestore.FieldValue.delete() } }, { merge: true });
    await x.ref.set({ tools: { [tool]: admin.firestore.FieldValue.delete() } }, { merge: true });
    await logActivity(x.ref, `${TOOL_KEYS[tool]} disconnected.`);
    return res.json({ ok: true });
  }
  if (!(await underLimit(`toolkey_${x.ref.id}`, 20))) return res.status(429).json({ error: 'Too many tries today. Please try tomorrow.' });
  if (x.b.sync === true) {
    const saved = (((await sref.get()).data() || {}).tools || {})[tool];
    if (!saved) return res.status(400).json({ error: 'Connect it first.' });
    try { return res.json({ ok: true, summary: await toolSync(x.ref.id, tool, saved, 3) }); } catch (e) {
      return res.status(400).json({ error: `Could not get the numbers: ${String(e.message).slice(0, 160)}` });
    }
  }
  const key = String(x.b.key || '').trim();
  if (key.length < 16 || key.length > 400 || /\s/.test(key)) return res.status(400).json({ error: 'Paste the full key, with no spaces.' });
  let info;
  try { info = await toolTest(tool, key); } catch (e) {
    return res.status(400).json({ error: `That key did not work: ${String(e.message).slice(0, 160)}` });
  }
  await sref.set({ tools: { [tool]: key } }, { merge: true });
  await x.ref.set({
    tools: { [tool]: { name: TOOL_KEYS[tool], account: String(info.name || '').slice(0, 80), last4: key.slice(-4), ok: true, at: admin.firestore.FieldValue.serverTimestamp() } },
    connections: { [SALES_TOOLS.includes(tool) ? `pos_${tool}` : 'email_tool']: true },
  }, { merge: true });
  await logActivity(x.ref, `${TOOL_KEYS[tool]} connected by key (${info.name}).`);
  let summary = '';
  try { summary = await toolSync(x.ref.id, tool, key, 30); } catch (e) { summary = `Connected, but the first sync failed: ${String(e.message).slice(0, 120)}`; }
  return res.json({ ok: true, account: info.name, summary });
});

// ===================== Demo (try the app without signing up) =====================
// A visitor signs in anonymously; this fills a made-up business into their own record.
// Anonymous users can read only their own record (rules) and can't call any other
// server function (caller() refuses them). Demo records are deleted after 24 hours.
const DEMO_HOURS = 24;
async function demoSeed(ref) {
  const now = new Date();
  const ym = (i) => new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - i, 1)).toISOString().slice(0, 7);
  const day = (i) => new Date(Date.now() - i * 86400000).toISOString().slice(0, 10);
  const ts = admin.firestore.FieldValue.serverTimestamp();
  const rnd = (a, b) => Math.round(a + Math.random() * (b - a));
  await ref.set({
    name: 'Demo visitor',
    seoBusiness: 'Spice Garden (demo)', seoArea: 'Leeds', businessType: 'Restaurant', seoCountry: 'GB',
    plan: 'pro', paid: true, demo: true, demoAt: ts, onboardSeen: true, autoApprove: true,
    services: ['social', 'seo', 'reviews', 'website', 'reports'],
    connections: { google: true, facebook: true, instagram: true, tiktok: true, website: true },
    tools: { square: { name: 'Square', account: 'Spice Garden', last4: 'DEMO', ok: true, summary: '30 days of sales' } },
    seoData: { rating: 4.6, reviews: 412, mapScore: 78 },
  });
  const b = db.batch();
  // 12 months of reach growing slowly.
  for (let i = 0; i < 12; i++) {
    const g = 1 + (11 - i) * 0.06;
    const m = ym(i);
    b.set(ref.collection('socialStats').doc(`${m}_google`), { month: m, platform: 'google', reach: Math.round(rnd(5200, 6400) * g), clicks: Math.round(rnd(380, 460) * g), by: 'auto', at: ts });
    b.set(ref.collection('socialStats').doc(`${m}_instagram`), { month: m, platform: 'instagram', followers: Math.round(1800 * g), reach: Math.round(rnd(3000, 4200) * g), engagement: Math.round(rnd(260, 380) * g), clicks: rnd(40, 90), by: 'auto', at: ts });
    b.set(ref.collection('socialStats').doc(`${m}_facebook`), { month: m, platform: 'facebook', followers: Math.round(950 * g), reach: Math.round(rnd(1500, 2300) * g), engagement: Math.round(rnd(90, 160) * g), by: 'auto', at: ts });
  }
  // 30 days of tracked link clicks and till sales.
  const ch = ['instagram', 'google', 'whatsapp', 'qr'];
  for (let i = 0; i < 30; i++) {
    const d = day(i);
    const clicks = {};
    let total = 0;
    for (const c of ch) { clicks[c] = rnd(1, 12); total += clicks[c]; }
    b.set(ref.collection('linkDays').doc(d), { date: d, total, ...clicks });
    b.set(ref.collection('salesDays').doc(`square_${d}`), { date: d, source: 'square', sales: rnd(900, 2100), orders: rnd(40, 95), currency: 'GBP', at: ts });
  }
  // Posts: some published, some waiting, some planned.
  const topics = ['Weekend biryani special', 'Meet our chef', 'Lunch deal £9.95', 'Customer review of the week', 'New dosa menu', 'Diwali party bookings', 'Behind the tandoor', 'Family Sunday feast'];
  topics.forEach((t, i) => {
    const off = i * 3 - 9;
    const date = new Date(Date.now() + off * 86400000).toISOString().slice(0, 10);
    b.set(ref.collection('posts').doc(`demo${i}`), {
      topic: t, date, time: '12:00', channels: ['google', 'instagram', 'facebook'],
      caption: `${t} at Spice Garden, Leeds 🍛\nFresh from our kitchen this week. Book a table or order online today!\n#leedsfood #indianfood #spicegarden`,
      status: off < 0 ? 'posted' : (i % 2 ? 'review' : 'approved'), createdAt: ts,
    });
  });
  await b.commit();
}

functions.http('demoStart', async (req, res) => {
  aiUid = null;
  if (cors(req, res)) return res.status(204).send('');
  if (req.method !== 'POST') return res.status(405).json({ error: 'Use POST.' });
  let c;
  try { c = await admin.auth().verifyIdToken((req.get('Authorization') || '').replace(/^Bearer\s+/i, '')); } catch (_) {
    return res.status(401).json({ error: 'Please try again.' });
  }
  if (!c.firebase || c.firebase.sign_in_provider !== 'anonymous') return res.status(400).json({ error: 'Demo only.' });
  const ref = db.collection('users').doc(c.uid);
  if ((await ref.get()).exists) return res.json({ ok: true });
  const ip = (req.get('x-forwarded-for') || req.ip || 'x').split(',')[0].trim();
  if (!(await underLimit(`demo_${ip}`, 5)) || !(await underLimit('demo_all', 300))) {
    return res.status(429).json({ error: 'The demo is busy right now. Please try again tomorrow.' });
  }
  await demoSeed(ref);
  return res.json({ ok: true });
});

// Deletes demo records and their anonymous logins after DEMO_HOURS (called from the nightly job).
async function demoCleanup() {
  const cutoff = new Date(Date.now() - DEMO_HOURS * 3600000);
  const all = await db.collection('users').where('demo', '==', true).select('demoAt').get();
  const old = { docs: all.docs.filter((d) => { const t = d.get('demoAt'); return !t || t.toDate() < cutoff; }).slice(0, 400) };
  old.size = old.docs.length;
  for (const d of old.docs) {
    try {
      await db.recursiveDelete(d.ref);
      await admin.auth().deleteUser(d.id).catch(() => {});
    } catch (e) { console.error('demoCleanup', d.id, e.message); }
  }
  return old.size;
}

// Nightly (Cloud Scheduler, private): refresh every client's tools, last 3 days of sales.
functions.http('toolSyncAll', async (req, res) => {
  aiUid = null;
  let demos = 0;
  try { demos = await demoCleanup(); } catch (e) { console.error('demoCleanup', e.message); }
  const snap = await db.collection('secure').get();
  let ok = 0, bad = 0;
  for (const d of snap.docs) {
    const tools = d.get('tools') || {};
    for (const [tool, key] of Object.entries(tools)) {
      if (!TOOL_KEYS[tool] || typeof key !== 'string') continue;
      try { await toolSync(d.id, tool, key, 3); ok++; } catch (_) { bad++; }
    }
  }
  return res.json({ ok, bad, demos });
});
