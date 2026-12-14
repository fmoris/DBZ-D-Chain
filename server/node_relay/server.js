"use strict";

const http = require("http");
const { WebSocketServer } = require("ws");

const PORT = parseInt(process.env.PORT || "8765", 10);
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CODE_LENGTH = 4;

let nextClientId = 1;
const clients = new Map(); // id -> { ws, room, isHost }
const rooms = new Map();   // code -> { code, isPublic, hostName, hostChar, stagePath, stageName, hostId, clientId, createdAt }
const quickQueue = [];     // Array<{ cid, charKey, stagePath, stageName, playerName }>

function getOpenPublicRooms() {
  const list = [];
  for (const room of rooms.values()) {
    if (room.isPublic && !room.clientId && clients.has(room.hostId)) {
      list.push({
        code: room.code,
        host_name: room.hostName,
        host_char: room.hostChar,
        stage_path: room.stagePath,
        stage_name: room.stageName,
        players: 1,
        max_players: 2,
      });
    }
  }
  return list;
}

const server = http.createServer((req, res) => {
  if (req.url === "/health" || req.url === "/") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(
      JSON.stringify({
        ok: true,
        service: "dbz-d-chain-relay",
        activeRooms: rooms.size,
        publicRooms: getOpenPublicRooms().length,
        quickQueue: quickQueue.length,
        connectedClients: clients.size,
      })
    );
    return;
  }
  res.writeHead(404);
  res.end("Not found");
});

const wss = new WebSocketServer({ server });

function sendJson(clientId, payload) {
  const entry = clients.get(clientId);
  if (!entry || entry.ws.readyState !== 1) return;
  try {
    entry.ws.send(JSON.stringify(payload));
  } catch (_) {}
}

function generateRoomCode() {
  for (let attempt = 0; attempt < 64; attempt++) {
    let code = "";
    for (let i = 0; i < CODE_LENGTH; i++) {
      code += CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)];
    }
    if (!rooms.has(code)) return code;
  }
  return "Z999";
}

function removeFromQuickQueue(clientId) {
  for (let i = quickQueue.length - 1; i >= 0; i--) {
    if (quickQueue[i].cid === clientId) {
      quickQueue.splice(i, 1);
    }
  }
}

function leaveRoom(clientId) {
  removeFromQuickQueue(clientId);
  const entry = clients.get(clientId);
  if (!entry || !entry.room) return;
  const code = entry.room;
  const room = rooms.get(code);
  if (room) {
    if (room.hostId === clientId) {
      if (room.clientId && clients.has(room.clientId)) {
        clients.get(room.clientId).room = "";
        sendJson(room.clientId, { t: "peer_left" });
      }
      rooms.delete(code);
      console.log(`[Relay] Sala ${code} cerrada (Host #${clientId} salio)`);
    } else if (room.clientId === clientId) {
      room.clientId = 0;
      if (room.hostId && clients.has(room.hostId)) {
        sendJson(room.hostId, { t: "peer_left" });
      }
      console.log(`[Relay] Cliente #${clientId} salio de sala ${code}`);
    }
  }
  entry.room = "";
  entry.isHost = false;
}

function handleQuickMatch(cid, msg) {
  leaveRoom(cid);
  const charKey = String(msg.char_key || "GOKU").toUpperCase();
  const stagePath = String(msg.stage_path || "res://cell_games_arena.tscn");
  const stageName = String(msg.stage_name || "ARENA DE CELL");
  const playerName = String(msg.player_name || charKey);

  // 1. Emparejar con alguien esperando en quickQueue
  while (quickQueue.length > 0) {
    const waiting = quickQueue.shift();
    if (!clients.has(waiting.cid) || waiting.cid === cid) continue;
    const code = generateRoomCode();
    rooms.set(code, {
      code,
      isPublic: false,
      hostName: waiting.playerName,
      hostChar: waiting.charKey,
      stagePath: waiting.stagePath,
      stageName: waiting.stageName,
      hostId: waiting.cid,
      clientId: cid,
      createdAt: Date.now(),
    });
    const hostEntry = clients.get(waiting.cid);
    const cliEntry = clients.get(cid);
    hostEntry.room = code;
    hostEntry.isHost = true;
    cliEntry.room = code;
    cliEntry.isHost = false;

    sendJson(waiting.cid, { t: "quick_matched", is_host: true, code, stage_path: waiting.stagePath });
    sendJson(cid, { t: "quick_matched", is_host: false, code, stage_path: waiting.stagePath });
    console.log(`[Relay] QuickMatch emparejado: #${waiting.cid} (Host) vs #${cid} (Client) en ${code}`);
    return;
  }

  // 2. Si no hay cola, unir automaticamente a la primera sala publica abierta
  for (const room of rooms.values()) {
    if (room.isPublic && !room.clientId && clients.has(room.hostId) && room.hostId !== cid) {
      room.clientId = cid;
      const cliEntry = clients.get(cid);
      cliEntry.room = room.code;
      cliEntry.isHost = false;
      sendJson(cid, { t: "quick_matched", is_host: false, code: room.code, stage_path: room.stagePath });
      sendJson(room.hostId, { t: "peer_joined", code: room.code });
      console.log(`[Relay] QuickMatch #${cid} unido a sala publica ${room.code}`);
      return;
    }
  }

  // 3. Encolar esperando rival
  quickQueue.push({ cid, charKey, stagePath, stageName, playerName });
  sendJson(cid, { t: "quick_searching", queue_size: quickQueue.length });
  console.log(`[Relay] Cliente #${cid} (${charKey}) buscando en QuickMatch (cola=${quickQueue.length})`);
}

wss.on("connection", (ws) => {
  const cid = nextClientId++;
  clients.set(cid, { ws, room: "", isHost: false });

  ws.on("message", (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString("utf8"));
    } catch (_) {
      return;
    }
    if (!msg || typeof msg !== "object") return;

    const t = String(msg.t || "");
    if (t === "create_room") {
      leaveRoom(cid);
      const code = generateRoomCode();
      const isPublic = msg.is_public !== false;
      const hostChar = String(msg.char_key || "GOKU").toUpperCase();
      const stagePath = String(msg.stage_path || "res://cell_games_arena.tscn");
      const stageName = String(msg.stage_name || (stagePath.includes("kami") ? "PALACIO DE KAMI" : "ARENA DE CELL"));
      const hostName = String(msg.host_name || hostChar);
      rooms.set(code, {
        code,
        isPublic,
        hostName,
        hostChar,
        stagePath,
        stageName,
        hostId: cid,
        clientId: 0,
        createdAt: Date.now(),
      });
      const entry = clients.get(cid);
      entry.room = code;
      entry.isHost = true;
      sendJson(cid, { t: "room_created", code, is_public: isPublic });
      console.log(`[Relay] Sala ${code} (${isPublic ? "PUBLICA" : "PRIVADA"}) creada por #${cid} (${hostChar})`);
    } else if (t === "list_rooms") {
      sendJson(cid, { t: "rooms_list", rooms: getOpenPublicRooms() });
    } else if (t === "quick_match") {
      handleQuickMatch(cid, msg);
    } else if (t === "cancel_quick_match") {
      removeFromQuickQueue(cid);
      sendJson(cid, { t: "quick_cancelled" });
    } else if (t === "join_room") {
      const code = String(msg.code || "").trim().toUpperCase();
      const room = rooms.get(code);
      if (!room) {
        sendJson(cid, { t: "error", msg: `Sala ${code} no encontrada` });
        return;
      }
      if (room.clientId) {
        sendJson(cid, { t: "error", msg: `Sala ${code} llena` });
        return;
      }
      leaveRoom(cid);
      room.clientId = cid;
      const entry = clients.get(cid);
      entry.room = code;
      entry.isHost = false;
      sendJson(cid, { t: "room_joined", code, stage_path: room.stagePath });
      sendJson(room.hostId, { t: "peer_joined", code });
      console.log(`[Relay] Cliente #${cid} unido a sala ${code}`);
    } else {
      const entry = clients.get(cid);
      if (!entry || !entry.room) return;
      const room = rooms.get(entry.room);
      if (!room) return;
      const targetId = room.hostId === cid ? room.clientId : room.hostId;
      if (targetId) sendJson(targetId, msg);
    }
  });

  ws.on("close", () => {
    leaveRoom(cid);
    clients.delete(cid);
  });

  ws.on("error", () => {
    leaveRoom(cid);
    clients.delete(cid);
  });
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`[Relay] DBZ: D-Chain Node Relay escuchando en puerto ${PORT}`);
});
