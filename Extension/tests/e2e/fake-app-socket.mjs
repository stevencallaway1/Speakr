#!/usr/bin/env node
// Stands in for the Speakr app behind the real speakr-bridge: serves the
// app's Unix socket ($SPEAKR_BRIDGE_SOCKET) with the fake app logic. Logs and
// commands work as in fake-host.mjs. Exits when the bridge disconnects.
import { unlinkSync } from "node:fs";
import { createServer } from "node:net";
import { createFakeApp, frame, frameReader, recorder, watchCommands } from "./fake-app.mjs";

const log = process.env.SPEAKR_FAKE_HOST_LOG;
const path = process.env.SPEAKR_BRIDGE_SOCKET;
const record = recorder(log);
let client = null;

const server = createServer((socket) => {
  client?.destroy();
  client = socket;
  record({ type: "app-connected" });
  const handle = createFakeApp((message) => socket.write(frame(message)), record);
  socket.on("data", frameReader(handle));
  socket.on("close", () => {
    if (client !== socket) return;
    record({ type: "closed" });
    process.exit(0);
  });
});

try {
  unlinkSync(path);
} catch {
  // No stale socket.
}
server.listen(path, () => record({ type: "app-started" }));
// Launched detached by speakr-bridge: don't linger if it never connects.
setTimeout(() => {
  if (!client) process.exit(0);
}, 60_000);
watchCommands(log, (message) => client?.write(frame(message)));
