'use strict';
// Relay de salas de Canicas: dos teléfonos se encuentran con un código de 5 letras y el relay
// les pasa lo que se mandan (el juego decide todo; aquí no se simula nada).
//
// Texto (JSON) = control:
//   cliente -> {op:'create', v, tok} | {op:'join', code, v, tok} | {op:'rejoin', code, tok}
//              {op:'free'} (host: la sala vuelve a estar libre) | {op:'leave'} (me voy de verdad) | {op:'ping'}
//              {op:'queue', v, tok, pts} (buscar rival) | {op:'unqueue'}
//   relay   -> {op:'room', code} | {op:'joined', code} | {op:'rejoined', other}
//              {op:'peer_in'} | {op:'peer_out'} (se cayó, puede volver) | {op:'peer_left'} (se fue)
//              {op:'closed'} (se acabó la sala) | {op:'error', e} | {op:'pong'}
//              {op:'queued', n} (sigues en la fila; n = cuántos buscan) y al encontrar rival:
//              {op:'room', code, mm:true} al que esperó más (será host) y {op:'joined', code, mm:true} al otro
//
// Emparejamiento: por ahora se junta a cualquier par de la misma versión, en orden de llegada (hay
// pocos jugadores; emparejar por nivel solo los hacía esperar). Los puntos se guardan para después.
// Binario = mensajes del juego: se reenvían tal cual al otro de la sala.

const http = require('http');
const crypto = require('crypto');
const { WebSocketServer } = require('ws');

const PORT = 8080;
const ABC = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';   // sin 0/O ni 1/I
const CODE_LEN = 5;
const GRACE_MS = 90_000;          // lugar guardado para quien se cayó
const MAX_ROOM_MS = 4 * 3600_000; // ninguna sala vive más de 4 horas
const MAX_ROOMS = 3000;
const MAX_PER_IP = 8;             // conexiones abiertas por IP
const CREATES_PER_MIN = 12;
const JOINS_PER_MIN = 30;         // también frena a quien adivina códigos
const MSG_RATE = 200;             // mensajes por segundo (promedio) por conexión
const MSG_BURST = 400;

const rooms = new Map();          // code -> {code, v, slots:[ws, ws], toks:[str, str], gone:[ms, ms], born}
const ipConns = new Map();
const ipCreates = new Map();
const ipJoins = new Map();
const waiting = new Set();        // conexiones buscando rival (ws.mm = {v, pts, since, tok})

function log(...a) { console.log(new Date().toISOString(), ...a); }

function newCode() {
  for (let i = 0; i < 30; i++) {
    const b = crypto.randomBytes(CODE_LEN);
    let c = '';
    for (let k = 0; k < CODE_LEN; k++) c += ABC[b[k] & 31];
    if (!rooms.has(c)) return c;
  }
  return null;
}

function allow(map, ip, limit) {
  const now = Date.now();
  const arr = (map.get(ip) || []).filter((t) => now - t < 60_000);
  if (arr.length >= limit) { map.set(ip, arr); return false; }
  arr.push(now);
  map.set(ip, arr);
  return true;
}

function sendJ(ws, o) {
  if (ws && ws.readyState === 1) ws.send(JSON.stringify(o));
}

function closeRoom(room, why) {
  rooms.delete(room.code);
  for (const ws of room.slots) {
    if (!ws) continue;
    ws.room = null;
    sendJ(ws, { op: 'closed', why });
    ws.close(1000);
  }
}

// Alguien se fue: definitive = se salió a propósito; si no, se le guarda el lugar un rato.
function onGone(ws, definitive) {
  const room = ws.room;
  if (!room) return;
  ws.room = null;
  const s = ws.slot;
  if (room.slots[s] !== ws) return;
  room.slots[s] = null;
  const other = room.slots[1 - s];
  if (definitive) {
    if (s === 0) { closeRoom(room, 'host'); return; }   // sin host no hay partida
    room.toks[1] = '';
    room.gone[1] = 0;
    sendJ(other, { op: 'peer_left' });
    return;
  }
  room.gone[s] = Date.now();
  sendJ(other, { op: 'peer_out' });
}

function onText(ws, m) {
  switch (m.op) {
    case 'create': {
      if (ws.room) return;
      if (rooms.size >= MAX_ROOMS || !allow(ipCreates, ws.ip, CREATES_PER_MIN)) return sendJ(ws, { op: 'error', e: 'ocupado' });
      const code = newCode();
      if (!code) return sendJ(ws, { op: 'error', e: 'ocupado' });
      const room = { code, v: Number(m.v) || 0, slots: [ws, null], toks: [String(m.tok || '').slice(0, 40), ''], gone: [0, 0], born: Date.now() };
      rooms.set(code, room);
      ws.room = room;
      ws.slot = 0;
      sendJ(ws, { op: 'room', code });
      return;
    }
    case 'join': {
      if (ws.room) return;
      if (!allow(ipJoins, ws.ip, JOINS_PER_MIN)) return sendJ(ws, { op: 'error', e: 'espera' });
      const room = rooms.get(String(m.code || '').toUpperCase());
      if (!room) return sendJ(ws, { op: 'error', e: 'no_existe' });
      if ((Number(m.v) || 0) !== room.v) return sendJ(ws, { op: 'error', e: 'version' });
      if (room.slots[1] || room.toks[1] || !room.slots[0]) return sendJ(ws, { op: 'error', e: 'llena' });
      room.slots[1] = ws;
      room.toks[1] = String(m.tok || '').slice(0, 40);
      room.gone[1] = 0;
      ws.room = room;
      ws.slot = 1;
      sendJ(ws, { op: 'joined', code: room.code });
      sendJ(room.slots[0], { op: 'peer_in' });
      return;
    }
    case 'rejoin': {
      if (ws.room) return;
      if (!allow(ipJoins, ws.ip, JOINS_PER_MIN)) return sendJ(ws, { op: 'error', e: 'espera' });
      const room = rooms.get(String(m.code || '').toUpperCase());
      const tok = String(m.tok || '');
      const s = room && tok ? room.toks.indexOf(tok) : -1;
      if (s < 0) return sendJ(ws, { op: 'error', e: 'no_existe' });
      const old = room.slots[s];
      if (old && old !== ws) { old.room = null; old.terminate(); }
      room.slots[s] = ws;
      room.gone[s] = 0;
      ws.room = room;
      ws.slot = s;
      const other = room.slots[1 - s];
      sendJ(ws, { op: 'rejoined', other: !!(other && other.readyState === 1) });
      sendJ(other, { op: 'peer_in' });
      return;
    }
    case 'free': {
      const room = ws.room;
      if (!room || ws.slot !== 0) return;
      const g = room.slots[1];
      if (g) { g.room = null; sendJ(g, { op: 'closed', why: 'host' }); g.close(1000); }
      room.slots[1] = null;
      room.toks[1] = '';
      room.gone[1] = 0;
      return;
    }
    case 'queue': {
      if (ws.room || ws.mm) return;
      if (!allow(ipCreates, ws.ip, CREATES_PER_MIN)) return sendJ(ws, { op: 'error', e: 'espera' });
      if (rooms.size >= MAX_ROOMS) return sendJ(ws, { op: 'error', e: 'ocupado' });
      ws.mm = { v: Number(m.v) || 0, pts: Math.max(0, Math.min(100000, Number(m.pts) || 0)), since: Date.now(), tok: String(m.tok || '').slice(0, 40) };
      waiting.add(ws);
      sendJ(ws, { op: 'queued', n: waiting.size });
      matchmake();
      return;
    }
    case 'unqueue':
      if (ws.mm) { waiting.delete(ws); ws.mm = null; }
      return;
    case 'ping':
      sendJ(ws, { op: 'pong' });
      return;
    case 'leave':
      onGone(ws, true);
      ws.close(1000);
      return;
  }
}

// Cuántos puntos de diferencia se aceptan. Por ahora sin límite: cualquiera contra cualquiera.
// (Para emparejar por nivel: devolver una ventana que crezca con la espera, p. ej. 150 + 60 * seg.)
function pointsWindow(_waitMs) {
  return Infinity;
}

function matchmake() {
  const now = Date.now();
  const list = [...waiting].filter((w) => w.readyState === 1).sort((a, b) => a.mm.since - b.mm.since);
  const used = new Set();
  for (let i = 0; i < list.length; i++) {
    const a = list[i];
    if (used.has(a)) continue;
    let best = null;
    let bestD = Infinity;
    for (let j = i + 1; j < list.length; j++) {
      const b = list[j];
      if (used.has(b) || b.mm.v !== a.mm.v || (b.mm.tok && b.mm.tok === a.mm.tok)) continue;
      const d = Math.abs(a.mm.pts - b.mm.pts);
      const ok = pointsWindow(Math.max(now - a.mm.since, now - b.mm.since));
      if (d <= ok && d < bestD) { best = b; bestD = d; }
    }
    if (!best) continue;
    const code = newCode();
    if (!code) return;
    used.add(a); used.add(best);
    waiting.delete(a); waiting.delete(best);
    // el que esperó más es el host
    const room = { code, v: a.mm.v, slots: [a, best], toks: [a.mm.tok, best.mm.tok], gone: [0, 0], born: now, mm: true };
    rooms.set(code, room);
    a.room = room; a.slot = 0; a.mm = null;
    best.room = room; best.slot = 1; best.mm = null;
    sendJ(a, { op: 'room', code, mm: true });
    sendJ(best, { op: 'joined', code, mm: true });
    log('pareja', code, 'dif', bestD);
  }
}

function onMsg(ws, data, isBinary) {
  // cubeta de mensajes: quien inunda pierde mensajes y, si sigue, la conexión
  const now = Date.now();
  ws.tokens = Math.min(MSG_BURST, ws.tokens + ((now - ws.last) * MSG_RATE) / 1000);
  ws.last = now;
  if (ws.tokens < 1) {
    if (++ws.over > 2000) ws.close(1008, 'flood');
    return;
  }
  ws.tokens -= 1;
  if (isBinary) {
    const room = ws.room;
    if (!room) return;
    const other = room.slots[1 - ws.slot];
    if (other && other.readyState === 1) other.send(data, { binary: true });
    return;
  }
  if (data.length > 2048) return;
  let m;
  try { m = JSON.parse(data.toString()); } catch { return; }
  if (m && typeof m === 'object') onText(ws, m);
}

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'content-type': 'text/plain; charset=utf-8' });
  res.end(`canicas relay ok · salas ${rooms.size} · buscando ${waiting.size}\n`);
});
const wss = new WebSocketServer({ server, maxPayload: 128 * 1024 });

wss.on('connection', (ws, req) => {
  const ip = String(req.headers['x-real-ip'] || String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || req.socket.remoteAddress || '?');
  const n = (ipConns.get(ip) || 0) + 1;
  if (n > MAX_PER_IP) { ws.close(1013, 'muchas'); return; }
  ipConns.set(ip, n);
  Object.assign(ws, { ip, room: null, slot: -1, alive: true, tokens: MSG_BURST, last: Date.now(), over: 0, mm: null });
  ws.on('pong', () => { ws.alive = true; });
  ws.on('message', (data, isBinary) => onMsg(ws, data, isBinary));
  ws.on('error', () => {});
  ws.on('close', () => {
    const left = (ipConns.get(ip) || 1) - 1;
    if (left <= 0) ipConns.delete(ip); else ipConns.set(ip, left);
    if (ws.mm) { waiting.delete(ws); ws.mm = null; }
    onGone(ws, false);
  });
});

// conexiones muertas (el teléfono se fue sin avisar)
setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws.alive) { ws.terminate(); continue; }
    ws.alive = false;
    try { ws.ping(); } catch {}
  }
}, 20_000);

// lugares que nadie reclamó y salas viejas
setInterval(() => {
  const now = Date.now();
  for (const room of [...rooms.values()]) {
    if (now - room.born > MAX_ROOM_MS) { closeRoom(room, 'vieja'); continue; }
    if (!room.slots[0] && room.gone[0] && now - room.gone[0] > GRACE_MS) { closeRoom(room, 'host'); continue; }
    if (!room.slots[1] && room.gone[1] && now - room.gone[1] > GRACE_MS) {
      room.toks[1] = '';
      room.gone[1] = 0;
      sendJ(room.slots[0], { op: 'peer_left' });
    }
  }
  for (const map of [ipCreates, ipJoins]) {
    for (const [ip, arr] of map) if (!arr.some((t) => now - t < 60_000)) map.delete(ip);
  }
}, 5_000);

// la fila: se reintenta emparejar (la ventana de puntos crece) y se avisa cuántos buscan
setInterval(() => {
  for (const w of [...waiting]) if (w.readyState !== 1) waiting.delete(w);
  matchmake();
  for (const w of waiting) sendJ(w, { op: 'queued', n: waiting.size });
}, 1_000);

server.listen(PORT, () => log(`relay en :${PORT}`));
