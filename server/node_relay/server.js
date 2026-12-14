"use strict";

const http = require("http");
const { WebSocketServer } = require("ws");

const PORT = parseInt(process.env.PORT || "8765", 10);
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CODE_LENGTH = 4;

let nextClientId = 1;
const clients = new Map(); // id -> { ws, room, isHost }
const rooms = new Map();   // code -> { hostId, clientId }

const server = http.createServer((req, res) => {
  if (req.url === "/health" || req.url === "/") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(
      JSON.stringify({
        ok: true,
        service: "dbz-d-chain-relay",
        activeRooms: rooms.size,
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

function leaveRoom(clientId) {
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
      rooms.set(code, { hostId: cid, clientId: 0 });
      const entry = clients.get(cid);
      entry.room = code;
      entry.isHost = true;
      sendJson(cid, { t: "room_created", code });
      console.log(`[Relay] Sala ${code} creada por #${cid}`);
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
      sendJson(cid, { t: "room_joined", code });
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
