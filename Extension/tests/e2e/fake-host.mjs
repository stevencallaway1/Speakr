#!/usr/bin/env node
// Stands in for speakr-bridge plus the Speakr app in Playwright tests: it
// speaks the native messaging protocol on stdin/stdout itself. Every message
// from the extension is appended to $SPEAKR_FAKE_HOST_LOG; JSON lines in
// "$SPEAKR_FAKE_HOST_LOG.cmd" are sent to the extension.
import { createFakeApp, frame, frameReader, recorder, watchCommands } from "./fake-app.mjs";

const log = process.env.SPEAKR_FAKE_HOST_LOG;
const record = recorder(log);
const send = (message) => process.stdout.write(frame(message));

record({ type: "launched", origin: process.argv[2] });
send({ type: "link", app: "connected" });

const handle = createFakeApp(send, record);
process.stdin.on("data", frameReader(handle));
process.stdin.on("end", () => {
  record({ type: "closed" });
  process.exit(0);
});
watchCommands(log, (message) => {
  if (message.type === "test-exit") process.exit(0);
  send(message);
});
