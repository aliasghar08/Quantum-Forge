// ============================================================================
// Quantum Forge — Hot-Index Search & Gzip Decompression Web Worker
// ----------------------------------------------------------------------------
// Fetches public_hot_index.json.gz, streams through DecompressionStream('gzip'),
// parses JSON, builds Soundex/token indices, and scores queries off-thread.
// ============================================================================

let _records = [];
let _indexed = false;

function soundex(word) {
  if (!word) return '';
  const s = word.toUpperCase().replace(/[^A-Z]/g, '');
  if (!s) return '';
  const map = { B:1,F:1,P:1,V:1, C:2,G:2,J:2,K:2,Q:2,S:2,X:2,Z:2, D:3,T:3, L:4, M:5,N:5, R:6 };
  let code = s[0];
  let prev = map[s[0]] || 0;
  for (let i = 1; i < s.length && code.length < 4; i++) {
    const c = map[s[i]] || 0;
    if (c !== 0 && c !== prev) code += String(c);
    prev = c;
  }
  return code.padEnd(4, '0');
}

async function loadHotIndex(url, maxItems) {
  if (_indexed && _records.length > 0) {
    return _records.length;
  }
  const resp = await fetch(url);
  if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
  let text = '';
  if (typeof DecompressionStream !== 'undefined' && resp.body) {
    const ds = new DecompressionStream('gzip');
    const decompressed = resp.body.pipeThrough(ds);
    text = await new Response(decompressed).text();
  } else {
    text = await resp.text();
  }
  const parsed = JSON.parse(text);
  const cap = typeof maxItems === 'number' && maxItems > 0 ? maxItems : parsed.length;
  const slice = Array.isArray(parsed) ? parsed.slice(0, cap) : [];
  _records = slice.map(item => {
    const name = String(item.name || item.n || '');
    const iupac = String(item.iupacName || item.i || '');
    const cat = String(item.category || item.c || '');
    const searchBlob = `${name} ${iupac} ${cat}`.toLowerCase();
    const tokens = searchBlob.split(/[^a-z0-9]+/).filter(Boolean);
    const sdx = tokens.slice(0, 6).map(soundex);
    return { raw: item, searchBlob, tokens, sdx };
  });
  _indexed = true;
  return _records.length;
}

function searchRecords(query, limit) {
  const q = String(query || '').trim().toLowerCase();
  const maxOut = limit || 40;
  if (!q) return _records.slice(0, maxOut).map(r => r.raw);

  const qTokens = q.split(/[^a-z0-9]+/).filter(Boolean);
  const qSdx = qTokens.map(soundex);
  const scored = [];

  for (let i = 0; i < _records.length; i++) {
    const rec = _records[i];
    let score = 0;
    if (rec.searchBlob.includes(q)) score += 10;
    for (const qt of qTokens) {
      if (rec.tokens.some(t => t.startsWith(qt))) score += 4;
    }
    for (const qs of qSdx) {
      if (rec.sdx.includes(qs)) score += 2;
    }
    if (score > 0) scored.push({ score, raw: rec.raw });
  }
  scored.sort((a, b) => b.score - a.score);
  return scored.slice(0, maxOut).map(s => s.raw);
}

self.onmessage = async function (ev) {
  const msg = ev.data || {};
  const id = msg.id;
  try {
    if (msg.type === 'init') {
      const count = await loadHotIndex(msg.url || '../data/public_hot_index.json.gz', msg.maxItems);
      self.postMessage({ id, ok: true, count });
    } else if (msg.type === 'search') {
      const items = searchRecords(msg.query, msg.limit);
      self.postMessage({ id, ok: true, items });
    } else {
      self.postMessage({ id, ok: false, error: 'Unknown worker message type' });
    }
  } catch (err) {
    self.postMessage({ id, ok: false, error: String(err) });
  }
};
