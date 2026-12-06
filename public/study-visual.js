(function (root, factory) {
  const api = factory();
  if (typeof module !== 'undefined' && module.exports) {
    module.exports = api;
  } else {
    root.StudyVisual = api;
  }
})(typeof globalThis !== 'undefined' ? globalThis : window, function () {
  const PALETTE = ['#10b981', '#38bdf8', '#f59e0b', '#a855f7', '#fb7185', '#2dd4bf'];

  const CONSTANTS = {
    pi: Math.PI,
    e: Math.E,
  };

  const FUNCTIONS = {
    sin: Math.sin,
    cos: Math.cos,
    tan: Math.tan,
    asin: Math.asin,
    acos: Math.acos,
    atan: Math.atan,
    abs: Math.abs,
    sqrt: Math.sqrt,
    ln: Math.log,
    log: (v) => (Math.log10 ? Math.log10(v) : Math.log(v) / Math.LN10),
    exp: Math.exp,
    floor: Math.floor,
    ceil: Math.ceil,
  };

  function normalizeMathExpression(raw) {
    let s = String(raw || '').trim();
    if (!s) return '';
    // Strip leading "y =" or "f(x) =" if user/AI passed full equation
    s = s.replace(/^(?:[yf]\s*\(\s*x\s*\)|y)\s*=\s*/i, '');
    s = s
      .replace(/−/g, '-')
      .replace(/[×·]/g, '*')
      .replace(/÷/g, '/')
      .replace(/π/g, 'pi')
      .replace(/²/g, '^2')
      .replace(/³/g, '^3');
    return s;
  }

  function tokenizeMath(expr) {
    const tokens = [];
    let i = 0;
    while (i < expr.length) {
      const ch = expr[i];
      if (/\s/.test(ch)) {
        i += 1;
        continue;
      }
      if (/[0-9.]/.test(ch)) {
        let numStr = '';
        let dots = 0;
        while (i < expr.length && /[0-9.]/.test(expr[i])) {
          if (expr[i] === '.') dots += 1;
          if (dots > 1) throw new Error('Invalid number literal');
          numStr += expr[i];
          i += 1;
        }
        tokens.push({ type: 'num', value: Number(numStr) });
        continue;
      }
      if (/[a-zA-Z]/.test(ch)) {
        let ident = '';
        while (i < expr.length && /[a-zA-Z0-9_]/.test(expr[i])) {
          ident += expr[i];
          i += 1;
        }
        tokens.push({ type: 'id', value: ident.toLowerCase() });
        continue;
      }
      if ('+-*/^%(),'.includes(ch)) {
        tokens.push({ type: ch });
        i += 1;
        continue;
      }
      throw new Error(`Unsupported math char: ${ch}`);
    }

    // Insert implicit multiplication tokens (e.g. 2x, 2(x+1), x(x-1), (x+1)(x-1), 2sin(x))
    const expanded = [];
    for (let j = 0; j < tokens.length; j += 1) {
      const curr = tokens[j];
      if (expanded.length > 0) {
        const prev = expanded[expanded.length - 1];
        const prevIsVal =
          prev.type === 'num' ||
          prev.type === ')' ||
          (prev.type === 'id' && !FUNCTIONS[prev.value]);
        const currStartsVal =
          curr.type === 'num' ||
          curr.type === 'id' ||
          curr.type === '(';
        if (prevIsVal && currStartsVal) {
          expanded.push({ type: '*' });
        }
      }
      expanded.push(curr);
    }
    return expanded;
  }

  function compileMathExpr(rawExpr) {
    const cleaned = normalizeMathExpression(rawExpr);
    if (!cleaned) return null;
    const tokens = tokenizeMath(cleaned);
    let pos = 0;

    const peek = () => tokens[pos];
    const consume = () => {
      const tok = tokens[pos];
      pos += 1;
      return tok;
    };

    function parseExpr() {
      let node = parseTerm();
      while (peek() && (peek().type === '+' || peek().type === '-')) {
        const op = consume().type;
        const right = parseTerm();
        const left = node;
        node = (x) => (op === '+' ? left(x) + right(x) : left(x) - right(x));
      }
      return node;
    }

    function parseTerm() {
      let node = parsePower();
      while (peek() && (peek().type === '*' || peek().type === '/' || peek().type === '%')) {
        const op = consume().type;
        const right = parsePower();
        const left = node;
        node = (x) => {
          const a = left(x);
          const b = right(x);
          if (op === '*') return a * b;
          if (op === '/') return a / b;
          return a % b;
        };
      }
      return node;
    }

    function parsePower() {
      const base = parseUnary();
      if (peek() && peek().type === '^') {
        consume();
        const expNode = parsePower(); // right-associative
        return (x) => Math.pow(base(x), expNode(x));
      }
      return base;
    }

    function parseUnary() {
      if (peek() && (peek().type === '+' || peek().type === '-')) {
        const op = consume().type;
        const inner = parseUnary();
        return op === '-' ? (x) => -inner(x) : inner;
      }
      return parsePrimary();
    }

    function parsePrimary() {
      const tok = peek();
      if (!tok) throw new Error('Unexpected end of expression');
      if (tok.type === 'num') {
        consume();
        const val = tok.value;
        return () => val;
      }
      if (tok.type === '(') {
        consume();
        const inner = parseExpr();
        if (!peek() || peek().type !== ')') {
          throw new Error('Missing closing parenthesis');
        }
        consume();
        return inner;
      }
      if (tok.type === 'id') {
        consume();
        const name = tok.value;
        if (name === 'x') return (x) => x;
        if (Object.prototype.hasOwnProperty.call(CONSTANTS, name)) {
          const c = CONSTANTS[name];
          return () => c;
        }
        if (FUNCTIONS[name] || name === 'pow') {
          if (!peek() || peek().type !== '(') {
            throw new Error(`Expected '(' after ${name}`);
          }
          consume();
          const args = [parseExpr()];
          while (peek() && peek().type === ',') {
            consume();
            args.push(parseExpr());
          }
          if (!peek() || peek().type !== ')') {
            throw new Error(`Expected ')' for ${name}`);
          }
          consume();
          if (name === 'pow' && args.length >= 2) {
            return (x) => Math.pow(args[0](x), args[1](x));
          }
          const fn = FUNCTIONS[name] || Math.pow;
          return (x) => fn(args[0](x));
        }
        throw new Error(`Unknown identifier: ${name}`);
      }
      throw new Error(`Unexpected token: ${tok.type}`);
    }

    const compiled = parseExpr();
    if (pos < tokens.length) {
      throw new Error('Trailing tokens in expression');
    }
    return compiled;
  }

  function evalMathExpr(rawExpr, x) {
    try {
      const fn = compileMathExpr(rawExpr);
      if (!fn) return NaN;
      return fn(x);
    } catch {
      return NaN;
    }
  }

  function esc(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function niceStep(range, targetTicks = 6) {
    const raw = range / Math.max(2, targetTicks);
    const mag = Math.pow(10, Math.floor(Math.log10(raw || 1)));
    const norm = raw / mag;
    let nice = 1;
    if (norm > 5) nice = 10;
    else if (norm > 2) nice = 5;
    else if (norm > 1) nice = 2;
    return nice * mag;
  }

  function fmtTick(v) {
    if (Math.abs(v) < 1e-9) return '0';
    return Number(v.toFixed(2)).toString();
  }

  function renderFunctionPlotSvg(visual) {
    const W = 400;
    const H = 260;
    const padL = 40;
    const padR = 16;
    const padT = 18;
    const padB = 28;
    const plotW = W - padL - padR;
    const plotH = H - padT - padB;

    const [xMin, xMax] = Array.isArray(visual.xRange) && visual.xRange.length === 2 ? visual.xRange : [-6, 6];
    const [yMin, yMax] = Array.isArray(visual.yRange) && visual.yRange.length === 2 ? visual.yRange : [-6, 6];
    const toPxX = (x) => padL + ((x - xMin) / (xMax - xMin)) * plotW;
    const toPxY = (y) => padT + ((yMax - y) / (yMax - yMin)) * plotH;

    let grid = '';
    const xStep = niceStep(xMax - xMin, 6);
    for (let x = Math.ceil(xMin / xStep) * xStep; x <= xMax + xStep * 0.001; x += xStep) {
      const px = toPxX(x);
      grid += `<line x1="${px.toFixed(1)}" y1="${padT}" x2="${px.toFixed(1)}" y2="${H - padB}" stroke="rgba(148,163,184,0.16)" stroke-width="1"/>`;
      grid += `<text x="${px.toFixed(1)}" y="${H - padB + 14}" fill="#94a3b8" font-size="9.5" text-anchor="middle">${fmtTick(x)}</text>`;
    }
    const yStep = niceStep(yMax - yMin, 5);
    for (let y = Math.ceil(yMin / yStep) * yStep; y <= yMax + yStep * 0.001; y += yStep) {
      const py = toPxY(y);
      grid += `<line x1="${padL}" y1="${py.toFixed(1)}" x2="${W - padR}" y2="${py.toFixed(1)}" stroke="rgba(148,163,184,0.16)" stroke-width="1"/>`;
      grid += `<text x="${padL - 6}" y="${(py + 3).toFixed(1)}" fill="#94a3b8" font-size="9.5" text-anchor="end">${fmtTick(y)}</text>`;
    }

    // Coordinate axes
    let axes = '';
    if (xMin <= 0 && xMax >= 0) {
      const x0 = toPxX(0);
      axes += `<line x1="${x0.toFixed(1)}" y1="${padT}" x2="${x0.toFixed(1)}" y2="${H - padB}" stroke="#cbd5e1" stroke-width="1.4"/>`;
      axes += `<text x="${(x0 + 6).toFixed(1)}" y="${padT + 10}" fill="#e2e8f0" font-size="10" font-weight="700">y</text>`;
    }
    if (yMin <= 0 && yMax >= 0) {
      const y0 = toPxY(0);
      axes += `<line x1="${padL}" y1="${y0.toFixed(1)}" x2="${W - padR}" y2="${y0.toFixed(1)}" stroke="#cbd5e1" stroke-width="1.4"/>`;
      axes += `<text x="${W - padR - 4}" y="${(y0 - 6).toFixed(1)}" fill="#e2e8f0" font-size="10" font-weight="700" text-anchor="end">x</text>`;
    }

    // Shaded integral area if present
    let shadeMarkup = '';
    if (visual.shadedArea && Array.isArray(visual.functions) && visual.functions.length > 0) {
      const sa = visual.shadedArea;
      const fnObj = visual.functions[sa.funcIndex || 0] || visual.functions[0];
      let fn = null;
      try {
        fn = compileMathExpr(fnObj.expr);
      } catch {
        fn = null;
      }
      if (fn) {
        const a = Math.max(xMin, Math.min(sa.fromX, sa.toX));
        const b = Math.min(xMax, Math.max(sa.fromX, sa.toX));
        const baselineY = toPxY(Math.max(yMin, Math.min(yMax, 0)));
        const pts = [`${toPxX(a).toFixed(1)},${baselineY.toFixed(1)}`];
        const steps = 80;
        for (let i = 0; i <= steps; i += 1) {
          const x = a + ((b - a) * i) / steps;
          const y = fn(x);
          if (Number.isFinite(y)) {
            const clampedY = Math.max(yMin, Math.min(yMax, y));
            pts.push(`${toPxX(x).toFixed(1)},${toPxY(clampedY).toFixed(1)}`);
          }
        }
        pts.push(`${toPxX(b).toFixed(1)},${baselineY.toFixed(1)}`);
        shadeMarkup = `<polygon points="${pts.join(' ')}" fill="rgba(16,185,129,0.24)" stroke="rgba(16,185,129,0.5)" stroke-width="1"/>`;
      }
    }

    // Function curves
    let curves = '';
    const funcs = Array.isArray(visual.functions) ? visual.functions : [];
    const spanY = yMax - yMin;
    funcs.forEach((f, idx) => {
      let fn = null;
      try {
        fn = compileMathExpr(f.expr);
      } catch {
        fn = null;
      }
      if (!fn) return;
      const color = f.color || PALETTE[idx % PALETTE.length];
      const samples = 200;
      let seg = [];
      let pathD = '';
      let prevY = null;
      for (let i = 0; i <= samples; i += 1) {
        const x = xMin + ((xMax - xMin) * i) / samples;
        const y = fn(x);
        const valid = Number.isFinite(y) && y >= yMin - spanY * 0.45 && y <= yMax + spanY * 0.45;
        const jumpTooBig = prevY !== null && Math.abs(y - prevY) > spanY * 0.75;
        if (!valid || jumpTooBig) {
          if (seg.length > 1) {
            pathD += `M ${seg.join(' L ')} `;
          }
          seg = [];
          prevY = null;
          continue;
        }
        const px = toPxX(x).toFixed(1);
        const py = toPxY(y).toFixed(1);
        seg.push(`${px} ${py}`);
        prevY = y;
      }
      if (seg.length > 1) pathD += `M ${seg.join(' L ')}`;
      if (pathD) {
        curves += `<path d="${pathD}" fill="none" stroke="${esc(color)}" stroke-width="2.4" stroke-linecap="round"/>`;
      }
    });

    // Highlight points
    let ptsMarkup = '';
    const pts = Array.isArray(visual.points) ? visual.points : [];
    pts.forEach((p, idx) => {
      const px = toPxX(p.x);
      const py = toPxY(p.y);
      if (px < padL - 4 || px > W - padR + 4 || py < padT - 4 || py > H - padB + 4) return;
      const color = p.color || '#f59e0b';
      ptsMarkup += `<circle cx="${px.toFixed(1)}" cy="${py.toFixed(1)}" r="4.2" fill="${esc(color)}" stroke="#020617" stroke-width="1.5"/>`;
      if (p.label) {
        const textAnchor = px > W - 90 ? 'end' : 'start';
        const dx = textAnchor === 'end' ? -7 : 7;
        const dy = py < padT + 20 ? 13 : -7;
        ptsMarkup += `<text x="${(px + dx).toFixed(1)}" y="${(py + dy).toFixed(1)}" fill="#fef3c7" font-size="10" font-weight="700" text-anchor="${textAnchor}">${esc(p.label)}</text>`;
      } else if (idx < 6) {
        ptsMarkup += `<text x="${(px + 6).toFixed(1)}" y="${(py - 6).toFixed(1)}" fill="#e2e8f0" font-size="9.5">(${fmtTick(p.x)},${fmtTick(p.y)})</text>`;
      }
    });

    return `<svg viewBox="0 0 ${W} ${H}" class="study-visual-svg" role="img" aria-label="${esc(visual.title)}">
      <defs><clipPath id="plotClip"><rect x="${padL}" y="${padT}" width="${plotW}" height="${plotH}"/></clipPath></defs>
      <rect x="${padL}" y="${padT}" width="${plotW}" height="${plotH}" rx="4" fill="rgba(2,6,23,0.55)" stroke="rgba(148,163,184,0.22)"/>
      ${grid}
      ${axes}
      <g clip-path="url(#plotClip)">${shadeMarkup}${curves}</g>
      ${ptsMarkup}
    </svg>`;
  }

  function renderStatisticsChartSvg(visual) {
    const W = 400;
    const H = 240;
    if (visual.chartType === 'pie') {
      const vals = (visual.values || []).map((v) => Math.max(0, v));
      const total = vals.reduce((a, b) => a + b, 0) || 1;
      const cx = 115;
      const cy = 120;
      const r = 82;
      let startAngle = -Math.PI / 2;
      let slices = '';
      let legend = '';
      vals.forEach((val, idx) => {
        const frac = val / total;
        const sweep = frac * Math.PI * 2;
        const endAngle = startAngle + sweep;
        const x1 = cx + r * Math.cos(startAngle);
        const y1 = cy + r * Math.sin(startAngle);
        const x2 = cx + r * Math.cos(endAngle);
        const y2 = cy + r * Math.sin(endAngle);
        const largeArc = sweep > Math.PI ? 1 : 0;
        const color = PALETTE[idx % PALETTE.length];
        if (frac >= 0.999) {
          slices += `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${color}"/>`;
        } else if (frac > 0) {
          slices += `<path d="M ${cx} ${cy} L ${x1.toFixed(1)} ${y1.toFixed(1)} A ${r} ${r} 0 ${largeArc} 1 ${x2.toFixed(1)} ${y2.toFixed(1)} Z" fill="${color}" stroke="#020617" stroke-width="1.5"/>`;
        }
        const labelText = (visual.labels?.[idx] || `Nhóm ${idx + 1}`) + ` (${Math.round(frac * 100)}%)`;
        const ly = 38 + idx * 24;
        if (ly < H - 12) {
          legend += `<rect x="220" y="${ly - 9}" width="10" height="10" rx="2" fill="${color}"/>`;
          legend += `<text x="236" y="${ly}" fill="#e2e8f0" font-size="10.5">${esc(labelText)}</text>`;
        }
        startAngle = endAngle;
      });
      return `<svg viewBox="0 0 ${W} ${H}" class="study-visual-svg">${slices}${legend}</svg>`;
    }

    const padL = 44;
    const padR = 16;
    const padT = 18;
    const padB = 34;
    const plotW = W - padL - padR;
    const plotH = H - padT - padB;

    if (visual.chartType === 'normal') {
      const mean = Number.isFinite(visual.mean) ? visual.mean : 0;
      const stdDev = Number.isFinite(visual.stdDev) && visual.stdDev > 0 ? visual.stdDev : 1;
      const xMin = mean - 3.6 * stdDev;
      const xMax = mean + 3.6 * stdDev;
      const pdf = (x) => {
        const z = (x - mean) / stdDev;
        return Math.exp(-0.5 * z * z) / (stdDev * Math.sqrt(2 * Math.PI));
      };
      const peak = pdf(mean) * 1.15;
      const toPxX = (x) => padL + ((x - xMin) / (xMax - xMin)) * plotW;
      const toPxY = (y) => padT + ((peak - y) / peak) * plotH;

      let curvePts = [];
      for (let i = 0; i <= 140; i += 1) {
        const x = xMin + ((xMax - xMin) * i) / 140;
        curvePts.push(`${toPxX(x).toFixed(1)},${toPxY(pdf(x)).toFixed(1)}`);
      }
      let shadeMarkup = '';
      if (Number.isFinite(visual.highlightFrom) || Number.isFinite(visual.highlightTo)) {
        const a = Math.max(xMin, Number.isFinite(visual.highlightFrom) ? visual.highlightFrom : xMin);
        const b = Math.min(xMax, Number.isFinite(visual.highlightTo) ? visual.highlightTo : xMax);
        if (b > a) {
          const areaPts = [`${toPxX(a).toFixed(1)},${(H - padB).toFixed(1)}`];
          for (let i = 0; i <= 80; i += 1) {
            const x = a + ((b - a) * i) / 80;
            areaPts.push(`${toPxX(x).toFixed(1)},${toPxY(pdf(x)).toFixed(1)}`);
          }
          areaPts.push(`${toPxX(b).toFixed(1)},${(H - padB).toFixed(1)}`);
          shadeMarkup = `<polygon points="${areaPts.join(' ')}" fill="rgba(56,189,248,0.35)"/>`;
        }
      }
      let ticks = '';
      for (let k = -3; k <= 3; k += 1) {
        const xv = mean + k * stdDev;
        const px = toPxX(xv);
        ticks += `<line x1="${px.toFixed(1)}" y1="${H - padB}" x2="${px.toFixed(1)}" y2="${H - padB + 4}" stroke="#94a3b8"/>`;
        ticks += `<text x="${px.toFixed(1)}" y="${H - padB + 15}" fill="#cbd5e1" font-size="9.5" text-anchor="middle">${fmtTick(xv)}</text>`;
      }
      return `<svg viewBox="0 0 ${W} ${H}" class="study-visual-svg">
        <line x1="${padL}" y1="${H - padB}" x2="${W - padR}" y2="${H - padB}" stroke="#94a3b8" stroke-width="1.2"/>
        ${shadeMarkup}
        <polyline points="${curvePts.join(' ')}" fill="none" stroke="#10b981" stroke-width="2.5"/>
        ${ticks}
        <text x="${W / 2}" y="${H - 5}" fill="#94a3b8" font-size="10" text-anchor="middle">μ = ${fmtTick(mean)}, σ = ${fmtTick(stdDev)}</text>
      </svg>`;
    }

    // bar / histogram / line
    const vals = visual.values || [];
    const maxVal = Math.max(...vals, 1) * 1.15;
    const minVal = Math.min(...vals, 0);
    const span = maxVal - minVal || 1;
    const toPxY = (v) => padT + ((maxVal - v) / span) * plotH;
    const zeroY = toPxY(0);
    const n = Math.max(1, vals.length);
    const slotW = plotW / n;

    let shapes = '';
    if (visual.chartType === 'line') {
      const pts = vals.map((v, i) => `${(padL + slotW * (i + 0.5)).toFixed(1)},${toPxY(v).toFixed(1)}`);
      shapes += `<polyline points="${pts.join(' ')}" fill="none" stroke="#38bdf8" stroke-width="2.4"/>`;
      vals.forEach((v, i) => {
        const px = padL + slotW * (i + 0.5);
        const py = toPxY(v);
        shapes += `<circle cx="${px.toFixed(1)}" cy="${py.toFixed(1)}" r="4" fill="#10b981" stroke="#020617" stroke-width="1.4"/>`;
        shapes += `<text x="${px.toFixed(1)}" y="${(py - 7).toFixed(1)}" fill="#e2e8f0" font-size="9.5" text-anchor="middle">${fmtTick(v)}</text>`;
      });
    } else {
      const isHist = visual.chartType === 'histogram';
      const barPad = isHist ? 1 : Math.max(3, slotW * 0.22);
      vals.forEach((v, i) => {
        const bx = padL + slotW * i + barPad / 2;
        const bw = Math.max(4, slotW - barPad);
        const by = v >= 0 ? toPxY(v) : zeroY;
        const bh = Math.max(2, Math.abs(toPxY(v) - zeroY));
        const color = isHist ? '#10b981' : PALETTE[i % PALETTE.length];
        shapes += `<rect x="${bx.toFixed(1)}" y="${by.toFixed(1)}" width="${bw.toFixed(1)}" height="${bh.toFixed(1)}" rx="${isHist ? 1 : 4}" fill="${color}" fill-opacity="0.82"/>`;
        shapes += `<text x="${(bx + bw / 2).toFixed(1)}" y="${(by - 5).toFixed(1)}" fill="#e2e8f0" font-size="9.5" text-anchor="middle">${fmtTick(v)}</text>`;
      });
    }

    let xLabels = '';
    for (let i = 0; i < n; i += 1) {
      const lbl = visual.labels?.[i] || `${i + 1}`;
      const cx = padL + slotW * (i + 0.5);
      xLabels += `<text x="${cx.toFixed(1)}" y="${H - padB + 14}" fill="#cbd5e1" font-size="9" text-anchor="middle">${esc(lbl.slice(0, 12))}</text>`;
    }
    return `<svg viewBox="0 0 ${W} ${H}" class="study-visual-svg">
      <line x1="${padL}" y1="${padT}" x2="${padL}" y2="${H - padB}" stroke="#94a3b8" stroke-width="1.2"/>
      <line x1="${padL}" y1="${zeroY.toFixed(1)}" x2="${W - padR}" y2="${zeroY.toFixed(1)}" stroke="#94a3b8" stroke-width="1.2"/>
      ${shapes}
      ${xLabels}
    </svg>`;
  }

  function renderGeometrySvg(visual) {
    const W = 400;
    const H = 260;
    const pad = 26;
    const [xMin, xMax] = visual.xRange || [-1, 10];
    const [yMin, yMax] = visual.yRange || [-1, 10];
    const scale = Math.min((W - pad * 2) / (xMax - xMin), (H - pad * 2) / (yMax - yMin));
    const midX = (xMin + xMax) / 2;
    const midY = (yMin + yMax) / 2;
    const toPxX = (x) => W / 2 + (x - midX) * scale;
    const toPxY = (y) => H / 2 - (y - midY) * scale;

    let body = '';
    for (const poly of visual.polygons || []) {
      const pts = poly.points.map((p) => `${toPxX(p[0]).toFixed(1)},${toPxY(p[1]).toFixed(1)}`).join(' ');
      body += `<polygon points="${pts}" fill="${esc(poly.fill || 'rgba(16,185,129,0.14)')}" stroke="${esc(poly.stroke || '#38bdf8')}" stroke-width="1.8"/>`;
    }
    for (const c of visual.circles || []) {
      body += `<circle cx="${toPxX(c.cx).toFixed(1)}" cy="${toPxY(c.cy).toFixed(1)}" r="${(c.r * scale).toFixed(1)}" fill="none" stroke="${esc(c.color || '#a855f7')}" stroke-width="2" ${c.dashed ? 'stroke-dasharray="5 4"' : ''}/>`;
    }
    for (const s of visual.segments || []) {
      const x1 = toPxX(s.from[0]);
      const y1 = toPxY(s.from[1]);
      const x2 = toPxX(s.to[0]);
      const y2 = toPxY(s.to[1]);
      body += `<line x1="${x1.toFixed(1)}" y1="${y1.toFixed(1)}" x2="${x2.toFixed(1)}" y2="${y2.toFixed(1)}" stroke="${esc(s.color || '#e2e8f0')}" stroke-width="2" ${s.dashed ? 'stroke-dasharray="5 4"' : ''}/>`;
      if (s.label) {
        body += `<text x="${((x1 + x2) / 2).toFixed(1)}" y="${((y1 + y2) / 2 - 5).toFixed(1)}" fill="#fef3c7" font-size="10" font-weight="700" text-anchor="middle">${esc(s.label)}</text>`;
      }
    }
    for (const ra of visual.rightAngles || []) {
      const vx = toPxX(ra.vertex[0]);
      const vy = toPxY(ra.vertex[1]);
      const ux = toPxX(ra.armA[0]) - vx;
      const uy = toPxY(ra.armA[1]) - vy;
      const wx = toPxX(ra.armB[0]) - vx;
      const wy = toPxY(ra.armB[1]) - vy;
      const lenU = Math.hypot(ux, uy) || 1;
      const lenW = Math.hypot(wx, wy) || 1;
      const d = 10;
      const p1x = vx + (ux / lenU) * d;
      const p1y = vy + (uy / lenU) * d;
      const p3x = vx + (wx / lenW) * d;
      const p3y = vy + (wy / lenW) * d;
      const p2x = p1x + (wx / lenW) * d;
      const p2y = p1y + (wy / lenW) * d;
      body += `<polyline points="${p1x.toFixed(1)},${p1y.toFixed(1)} ${p2x.toFixed(1)},${p2y.toFixed(1)} ${p3x.toFixed(1)},${p3y.toFixed(1)}" fill="none" stroke="#f59e0b" stroke-width="1.5"/>`;
    }
    for (const p of visual.points || []) {
      const px = toPxX(p.x);
      const py = toPxY(p.y);
      body += `<circle cx="${px.toFixed(1)}" cy="${py.toFixed(1)}" r="4" fill="${esc(p.color || '#10b981')}" stroke="#020617" stroke-width="1.4"/>`;
      if (p.label) {
        const dy = py < H * 0.25 ? 14 : -7;
        body += `<text x="${(px + 6).toFixed(1)}" y="${(py + dy).toFixed(1)}" fill="#ffffff" font-size="11" font-weight="800">${esc(p.label)}</text>`;
      }
    }
    return `<svg viewBox="0 0 ${W} ${H}" class="study-visual-svg">${body}</svg>`;
  }

  function renderProbabilityTreeSvg(visual) {
    const W = 400;
    const branches = Array.isArray(visual.branches) ? visual.branches : [];
    const totalLeaves = branches.reduce(
      (sum, b) => sum + (Array.isArray(b.children) && b.children.length ? b.children.length : 1),
      0
    );
    const H = Math.max(200, totalLeaves * 38 + 30);
    const rootX = 44;
    const rootY = H / 2;
    const lvl1X = 185;
    const lvl2X = 335;

    let markup = '';
    let leafCursor = 0;
    const leafStep = (H - 32) / Math.max(1, totalLeaves);

    branches.forEach((b, bIdx) => {
      const children = Array.isArray(b.children) ? b.children : [];
      const span = Math.max(1, children.length);
      const startLeaf = leafCursor;
      const endLeaf = leafCursor + span - 1;
      const bY = 16 + ((startLeaf + endLeaf) / 2 + 0.5) * leafStep;
      const color = PALETTE[bIdx % PALETTE.length];

      markup += `<line x1="${rootX}" y1="${rootY.toFixed(1)}" x2="${lvl1X}" y2="${bY.toFixed(1)}" stroke="${color}" stroke-width="2"/>`;
      markup += `<text x="${((rootX + lvl1X) / 2).toFixed(1)}" y="${((rootY + bY) / 2 - 5).toFixed(1)}" fill="#fef3c7" font-size="9.5" font-weight="700" text-anchor="middle">${esc(b.prob)}</text>`;

      if (children.length > 0) {
        children.forEach((ch, cIdx) => {
          const cY = 16 + (startLeaf + cIdx + 0.5) * leafStep;
          markup += `<line x1="${lvl1X}" y1="${bY.toFixed(1)}" x2="${lvl2X}" y2="${cY.toFixed(1)}" stroke="#38bdf8" stroke-width="1.7"/>`;
          markup += `<text x="${((lvl1X + lvl2X) / 2).toFixed(1)}" y="${((bY + cY) / 2 - 4).toFixed(1)}" fill="#bae6fd" font-size="9" text-anchor="middle">${esc(ch.prob)}</text>`;
          markup += `<circle cx="${lvl2X}" cy="${cY.toFixed(1)}" r="12" fill="#0f172a" stroke="#10b981" stroke-width="1.5"/>`;
          markup += `<text x="${lvl2X}" y="${(cY + 3.5).toFixed(1)}" fill="#ffffff" font-size="9" font-weight="700" text-anchor="middle">${esc(ch.label.slice(0, 6))}</text>`;
          if (ch.outcome) {
            markup += `<text x="${lvl2X + 16}" y="${(cY + 3.5).toFixed(1)}" fill="#6ee7b7" font-size="9.5" font-weight="700">${esc(ch.outcome)}</text>`;
          }
        });
      } else if (b.outcome) {
        markup += `<text x="${lvl1X + 18}" y="${(bY + 3.5).toFixed(1)}" fill="#6ee7b7" font-size="9.5" font-weight="700">${esc(b.outcome)}</text>`;
      }

      markup += `<circle cx="${lvl1X}" cy="${bY.toFixed(1)}" r="13" fill="#0f172a" stroke="${color}" stroke-width="1.8"/>`;
      markup += `<text x="${lvl1X}" y="${(bY + 3.5).toFixed(1)}" fill="#ffffff" font-size="9.5" font-weight="700" text-anchor="middle">${esc(b.label.slice(0, 6))}</text>`;
      leafCursor += span;
    });

    markup += `<circle cx="${rootX}" cy="${rootY.toFixed(1)}" r="14" fill="#064e3b" stroke="#10b981" stroke-width="2"/>`;
    markup += `<text x="${rootX}" y="${(rootY + 4).toFixed(1)}" fill="#ffffff" font-size="10.5" font-weight="800" text-anchor="middle">${esc((visual.rootLabel || 'Ω').slice(0, 5))}</text>`;
    return `<svg viewBox="0 0 ${W} ${H}" class="study-visual-svg">${markup}</svg>`;
  }

  function renderStudyVisualSvg(visual) {
    if (!visual || typeof visual !== 'object') return '';
    if (visual.type === 'function_plot') return renderFunctionPlotSvg(visual);
    if (visual.type === 'statistics_chart') return renderStatisticsChartSvg(visual);
    if (visual.type === 'geometry') return renderGeometrySvg(visual);
    if (visual.type === 'probability_tree') return renderProbabilityTreeSvg(visual);
    return '';
  }

  return {
    compileMathExpr,
    evalMathExpr,
    renderStudyVisualSvg,
  };
});
