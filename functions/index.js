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
const ALLOWED_ORIGINS = ['https://orbhiker-cell.github.io', 'http://localhost:5050'];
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
    ['Description', !!p.editorialSummary, 10, 'Write a business description with your main dishes and area.'],
    ['10+ photos', photos >= 10, 15, 'Upload more photos: food, inside, outside, team (aim for 10+, add new ones weekly).'],
    ['Rating 4.5+', rating >= 4.5, 15, 'Ask happy customers for reviews and reply to every review.'],
    ['100+ reviews', reviews >= 100, 20, 'Use a QR card on tables and receipts to get more reviews.'],
  ];
  return { score: checks.reduce((s, c) => s + (c[1] ? c[2] : 0), 0), checks };
}

async function runCheck(business, area, keywordsText) {
  const found = await search({ textQuery: `${business} ${area}`, regionCode: 'GB' }, 'places.id');
  if (!found.length) throw new Error(`Could not find "${business}" near "${area}" on Google Maps.`);
  const p = await details(found[0].id,
    'id,displayName,formattedAddress,location,rating,userRatingCount,websiteUri,nationalPhoneNumber,' +
    'regularOpeningHours,photos,primaryTypeDisplayName,editorialSummary,businessStatus');
  const tid = p.id || found[0].id;
  const name = (p.displayName && p.displayName.text) || business;
  const { latitude: lat, longitude: lng } = p.location;
  const kind = ((p.primaryTypeDisplayName && p.primaryTypeDisplayName.text) || 'restaurant').toLowerCase();
  let kw = (keywordsText || '').split(',').map((s) => s.trim()).filter(Boolean);
  if (!kw.length) kw = [kind, `${kind} near me`, 'takeaway near me'];
  kw = kw.slice(0, 4);

  const { score, checks } = profileScore(p);
  const pts = grid(lat, lng);
  const wins = {};
  const ranks = {};
  for (const k of kw) {
    const row = [];
    for (let i = 0; i < pts.length; i += 5) {
      const batch = pts.slice(i, i + 5).map(([a, b]) =>
        search({
          textQuery: k, regionCode: 'GB', pageSize: 20,
          locationBias: { circle: { center: { latitude: a, longitude: b }, radius: BIAS_M } },
        }, 'places.id').catch(() => []));
      for (const res of await Promise.all(batch)) {
        const ids = res.map((x) => x.id);
        ids.slice(0, 3).forEach((id) => (wins[id] = (wins[id] || 0) + 1));
        const at = ids.indexOf(tid);
        row.push(at >= 0 ? at + 1 : null);
      }
    }
    ranks[k] = row;
  }
  const total = pts.length * kw.length;
  let top3 = 0, top10 = 0;
  for (const k of kw) for (const r of ranks[k]) { if (r && r <= 3) top3++; if (r && r <= 10) top10++; }
  const mapScore = total ? Math.round((100 * top3) / total) : 0;

  const topIds = Object.keys(wins).sort((a, b) => wins[b] - wins[a]).slice(0, 8);
  const comp = await Promise.all(topIds.map(async (id) => {
    const d = await details(id, 'id,displayName,rating,userRatingCount');
    return { name: (d.displayName && d.displayName.text) || id, rating: d.rating, reviews: d.userRatingCount, spots: wins[id], you: id === tid };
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
    'Position in Google Maps at 25 spots about 1 mile around you (1 = top, – = not in top 20).', '');
  const labels = ['North', '', 'Middle', '', 'South'];
  for (const k of kw) {
    md.push(`### "${k}"`, '', '| | West | | Centre | | East |', '|---|---|---|---|---|---|');
    for (let r = 0; r < GRID; r++)
      md.push(`| ${labels[r]} | ${ranks[k].slice(r * GRID, r * GRID + GRID).map((x) => (x == null ? '–' : x)).join(' | ')} |`);
    md.push('');
  }
  md.push('## Local competitors', '', 'Who shows in the top 3 most often across these searches.', '',
    '| Business | Top-3 spots | Rating | Reviews |', '|---|---|---|---|');
  for (const c of comp) md.push(`| ${c.you ? `**${c.name} (you)**` : c.name} | ${c.spots} | ${c.rating || '–'} | ${c.reviews || 0} |`);
  const todo = checks.filter((c) => !c[1]).map((c) => c[3]);
  if (mapScore < 50) {
    todo.push('Post on your Google profile every week (offers, dishes, events) to climb the map.');
    todo.push('Make sure your name, address and phone are exactly the same on your website, Facebook, Yelp, TripAdvisor and delivery apps.');
  }
  md.push('', '## What to do next', '');
  if (todo.length) todo.forEach((t, i) => md.push(`${i + 1}. ${t}`));
  else md.push('Great work: keep posting weekly and replying to every review.');
  const data = {
    profileScore: score, mapScore, top3, top10, total,
    rating: p.rating || null, reviews: p.userRatingCount || 0,
    keywords: kw,
    ranks: Object.fromEntries(kw.map((k) => [k, ranks[k].map((x) => x || 0)])),
    competitors: comp.map((c) => ({ name: c.name, rating: c.rating || null, reviews: c.reviews || 0, spots: c.spots, you: c.you })),
  };
  return { md: md.join('\n'), data };
}

// Runs the check for one client and saves the report, the heatmap data and a
// history point (users/{uid}/seoHistory/{yyyy-mm-dd}).
async function checkAndSave(ref, u) {
  const business = String(u.seoBusiness || '').slice(0, 100);
  const area = String(u.seoArea || '').slice(0, 120);
  await ref.set({ seoStatus: 'running', seoLastRun: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
  try {
    const { md, data } = await runCheck(business, area, String(u.seoKeywords || '').slice(0, 200));
    const now = admin.firestore.FieldValue.serverTimestamp();
    await ref.set({ seoReport: md.slice(0, 19000), seoReportAt: now, seoStatus: 'ready', seoData: data }, { merge: true });
    const day = new Date().toISOString().slice(0, 10);
    await ref.collection('seoHistory').doc(day).set({
      at: now, profileScore: data.profileScore, mapScore: data.mapScore,
      top3: data.top3, top10: data.top10, total: data.total,
      rating: data.rating, reviews: data.reviews,
    });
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
    await checkAndSave(ref, u);
    return res.json({ ok: true });
  } catch (e) {
    console.error('localSeo failed', target, e.message);
    return res.status(500).json({ error: e.message.startsWith('Could not find') ? e.message : 'The check failed. Please try again in a few minutes.' });
  }
});


// Weekly automatic tracking for every client with Local SEO set up.
// Private: only Cloud Scheduler (with the project's service identity) can call it.
functions.http('weeklyLocalSeo', async (req, res) => {
  const snap = await db.collection('users').where('seoBusiness', '>', '').limit(60).get();
  let ok = 0, failed = 0;
  for (const d of snap.docs) {
    const u = d.data();
    if (String(u.seoArea || '').length < 2) continue;
    try { await checkAndSave(d.ref, u); ok++; } catch (e) { failed++; console.error('weekly failed', d.id, e.message); }
  }
  console.log(`weekly local SEO: ${ok} ok, ${failed} failed`);
  res.json({ ok, failed });
});
