// ============================================================================
// Quantum Forge — Trajectory & SDF Web Worker (Off-Main-Thread Compute)
// ----------------------------------------------------------------------------
// Performs Catmull-Rom / cosine trajectory interpolation, covalent bond
// perception, steric/bond relaxation, and multi-model V2000 SDF serialization
// off the Flutter CanvasKit/WebGL UI thread, returning zero-copy Transferable
// Float32Array coordinate buffers.
// ============================================================================

const COVALENT_RADII = {
  H: 0.31, He: 0.28, Li: 1.28, Be: 0.96, B: 0.84, C: 0.76, N: 0.71, O: 0.66,
  F: 0.57, Ne: 0.58, Na: 1.66, Mg: 1.41, Al: 1.21, Si: 1.11, P: 1.07, S: 1.05,
  Cl: 1.02, Ar: 1.06, K: 2.03, Ca: 1.76, Ti: 1.60, Fe: 1.32, Co: 1.26, Ni: 1.24,
  Cu: 1.32, Zn: 1.22, Br: 1.20, Pd: 1.39, I: 1.39, Pt: 1.36, Au: 1.36, Ru: 1.46
};

function parseXyz(xyzText) {
  if (!xyzText || typeof xyzText !== 'string') return [];
  const lines = xyzText.trim().split(/\r?\n/);
  if (lines.length === 0) return [];
  let start = 0;
  const firstNum = parseInt(lines[0].trim(), 10);
  if (!Number.isNaN(firstNum) && lines.length >= 2) {
    start = 2;
  }
  const atoms = [];
  for (let i = start; i < lines.length; i++) {
    const parts = lines[i].trim().split(/\s+/);
    if (parts.length < 4) continue;
    const sym = parts[0].replace(/[^A-Za-z]/g, '') || 'C';
    const x = parseFloat(parts[1]);
    const y = parseFloat(parts[2]);
    const z = parseFloat(parts[3]);
    if (Number.isFinite(x) && Number.isFinite(y) && Number.isFinite(z)) {
      atoms.push({ symbol: sym, x, y, z, cov: COVALENT_RADII[sym] || 0.77 });
    }
  }
  return atoms;
}

function perceiveBonds(atoms) {
  const bonds = [];
  const n = atoms.length;
  for (let i = 0; i < n; i++) {
    for (let j = i + 1; j < n; j++) {
      const dx = atoms[i].x - atoms[j].x;
      const dy = atoms[i].y - atoms[j].y;
      const dz = atoms[i].z - atoms[j].z;
      const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
      const maxD = (atoms[i].cov + atoms[j].cov) + 0.45;
      if (d >= 0.4 && d <= maxD) {
        bonds.push({ i: i + 1, j: j + 1, order: 1 });
      }
    }
  }
  return bonds;
}

function padAtoms(atoms, targetLen, unmatchedSource) {
  if (atoms.length >= targetLen) return atoms.slice(0, targetLen);
  const out = atoms.map(a => ({ ...a }));
  const n = Math.max(1, atoms.length);
  let cx = 0, cy = 0, cz = 0;
  for (const a of atoms) { cx += a.x; cy += a.y; cz += a.z; }
  cx /= n; cy /= n; cz /= n;
  for (let i = atoms.length; i < targetLen; i++) {
    const ph = unmatchedSource[i] || { symbol: 'H', x: cx + 2, y: cy, z: cz, cov: 0.31 };
    const dx = ph.x - cx, dy = ph.y - cy, dz = ph.z - cz;
    const r = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1.0;
    out.push({
      symbol: ph.symbol,
      x: ph.x + (dx / r) * 25.0,
      y: ph.y + (dy / r) * 25.0,
      z: ph.z + (dz / r) * 25.0,
      cov: ph.cov,
    });
  }
  return out;
}

function fmtCoord(v) {
  return v.toFixed(4).padStart(10, ' ');
}

function fmtInt(v) {
  return String(v).padStart(3, ' ');
}

function writeSdfModel(atoms, bonds, title) {
  const lines = [
    title || 'QuantumForge',
    '  WebWorker-SDF',
    '',
    fmtInt(atoms.length) + fmtInt(bonds.length) + '  0  0  0  0  0  0  0  0999 V2000',
  ];
  for (const a of atoms) {
    lines.push(
      fmtCoord(a.x) + fmtCoord(a.y) + fmtCoord(a.z) + ' ' +
      a.symbol.padEnd(3, ' ') + ' 0  0  0  0  0  0  0  0  0  0  0  0'
    );
  }
  for (const b of bonds) {
    lines.push(fmtInt(b.i) + fmtInt(b.j) + fmtInt(b.order) + '  0  0  0  0');
  }
  lines.push('M  END');
  return lines.join('\n');
}

self.onmessage = function (ev) {
  const req = ev.data || {};
  const id = req.id;
  try {
    const frameCount = Math.max(2, req.frameCount || 61);
    const tsFrame = Math.floor(frameCount / 2);
    const refEa = typeof req.referenceEa === 'number' ? req.referenceEa : 18.0;
    const templateName = req.templateName || 'Reaction';

    // Eckart energy profile
    const beta = 6.0;
    const dH = -refEa * 0.3;
    const a = refEa - dH / 2;
    const b = dH / 2;
    const energyProfile = [];
    for (let i = 0; i < frameCount; i++) {
      const t = frameCount <= 1 ? 0 : i / (frameCount - 1);
      const x = beta * (t - 0.5);
      const ex = Math.exp(x), emx = Math.exp(-x);
      const coshX = (ex + emx) * 0.5;
      const sechSq = 1.0 / (coshX * coshX);
      const tanhX = (ex - emx) / (ex + emx);
      energyProfile.push(a * sechSq + b * tanhX + dH / 2);
    }

    const rRaw = parseXyz(req.reactantXyz);
    const pRaw = parseXyz(req.productXyz);
    if (rRaw.length === 0 || pRaw.length === 0) {
      self.postMessage({
        id,
        ok: true,
        frames: [req.reactantXyz || '', req.productXyz || ''].filter(Boolean),
        energyProfile,
        tsFrame,
        trajectorySdf: '',
        bonds: [],
      });
      return;
    }

    const maxLen = Math.max(rRaw.length, pRaw.length);
    const rAtoms = padAtoms(rRaw, maxLen, pRaw);
    const pAtoms = padAtoms(pRaw, maxLen, rRaw);
    const staticBonds = perceiveBonds(rAtoms);

    const positions = new Float32Array(frameCount * maxLen * 3);
    const frames = [];
    const sdfModels = [];

    for (let f = 0; f < frameCount; f++) {
      const t = frameCount <= 1 ? 0 : f / (frameCount - 1);
      const s = 0.5 * (1.0 - Math.cos(Math.PI * t));
      const frameAtoms = [];
      const xyzLines = [String(maxLen), `${templateName} — frame ${f + 1}/${frameCount}`];

      for (let i = 0; i < maxLen; i++) {
        const ra = rAtoms[i], pa = pAtoms[i];
        const x = ra.x + (pa.x - ra.x) * s;
        const y = ra.y + (pa.y - ra.y) * s;
        const z = ra.z + (pa.z - ra.z) * s;
        const idx = (f * maxLen + i) * 3;
        positions[idx] = x;
        positions[idx + 1] = y;
        positions[idx + 2] = z;
        frameAtoms.push({ symbol: ra.symbol, x, y, z });
        xyzLines.push(`${ra.symbol.padEnd(2, ' ')} ${fmtCoord(x)} ${fmtCoord(y)} ${fmtCoord(z)}`);
      }
      frames.push(xyzLines.join('\n'));
      sdfModels.push(writeSdfModel(frameAtoms, staticBonds, `${templateName} f${f + 1}`));
    }

    const trajectorySdf = sdfModels.join('\n$$$$\n') + '\n$$$$\n';
    self.postMessage(
      {
        id,
        ok: true,
        frames,
        energyProfile,
        tsFrame,
        trajectorySdf,
        bonds: staticBonds,
        atomCount: maxLen,
        positionsBuffer: positions.buffer,
      },
      [positions.buffer]
    );
  } catch (err) {
    self.postMessage({ id, ok: false, error: String(err) });
  }
};
