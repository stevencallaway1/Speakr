import { BRIDGE_HOST_NAME, BRIDGE_PROTOCOL_VERSION, type FromApp, type ToApp } from "../shared/bridge";

export type LinkStatus =
  /** The link is turned off in options. */
  | "off"
  | "connecting"
  /** The host is running and the Speakr app answered. */
  | "connected"
  /** The host is running but Speakr is closed or Browser companion is off. */
  | "app-unavailable"
  /** Chrome has no host registered: Speakr has never turned the companion on. */
  | "not-installed"
  | "error";

type Hello = Extract<FromApp, { type: "hello" }>;

/**
 * The native-messaging connection to `speakr-bridge`, which relays to the
 * Speakr app over a local socket. While open, Chrome keeps the service
 * worker alive, so the app can ask the extension to read the current page.
 */
export class NativeLink {
  private port: chrome.runtime.Port | null = null;
  private enabled = false;
  private _status: LinkStatus = "off";
  private _hello: Hello | null = null;
  private lastError = "";
  private readonly listeners = new Set<(message: FromApp) => void>();
  private readonly statusListeners = new Set<(status: LinkStatus) => void>();

  constructor(private readonly version: string) {}

  get status(): LinkStatus {
    return this._status;
  }

  get hello(): Hello | null {
    return this._hello;
  }

  get errorMessage(): string {
    return this.lastError;
  }

  setEnabled(enabled: boolean): void {
    this.enabled = enabled;
    if (enabled) this.connect();
    else this.disconnect();
  }

  /** (Re)connects if enabled or `force` is set; a no-op while connected. */
  connect(force = false): void {
    if (this.port || (!this.enabled && !force)) return;
    let port: chrome.runtime.Port;
    try {
      port = chrome.runtime.connectNative(BRIDGE_HOST_NAME);
    } catch (err) {
      this.lastError = String(err);
      this.setStatus("error");
      return;
    }
    this.port = port;
    this.setStatus("connecting");
    port.onMessage.addListener((message: FromApp) => this.handle(message));
    port.onDisconnect.addListener(() => {
      const message = chrome.runtime.lastError?.message ?? "";
      if (this.port !== port) return;
      this.port = null;
      this._hello = null;
      this.lastError = message;
      this.setStatus(/not found|forbidden/i.test(message) ? "not-installed" : this.enabled ? "error" : "off");
    });
    this.send({ type: "hello", protocol: BRIDGE_PROTOCOL_VERSION, client: "speakr-extension", version: this.version });
  }

  disconnect(): void {
    const port = this.port;
    this.port = null;
    this._hello = null;
    port?.disconnect();
    this.setStatus("off");
  }

  send(message: ToApp): boolean {
    if (!this.port) return false;
    this.port.postMessage(message);
    return true;
  }

  onMessage(listener: (message: FromApp) => void): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  onStatus(listener: (status: LinkStatus) => void): () => void {
    this.statusListeners.add(listener);
    return () => this.statusListeners.delete(listener);
  }

  /** Waits until the app has said hello, or the link fails, or time runs out. */
  async ready(timeoutMs: number): Promise<Hello | null> {
    if (this._hello) return this._hello;
    if (!this.port) this.connect(true);
    if (!this.port) return null;
    return new Promise((resolve) => {
      const done = (value: Hello | null) => {
        clearTimeout(timer);
        offMessage();
        offStatus();
        resolve(value);
      };
      const timer = setTimeout(() => done(this._hello), timeoutMs);
      const offMessage = this.onMessage((m) => {
        if (m.type === "hello") done(m);
      });
      const offStatus = this.onStatus((s) => {
        if (s === "not-installed" || s === "error" || s === "off") done(null);
      });
    });
  }

  private handle(message: FromApp): void {
    if (message.type === "hello") {
      this._hello = message;
      this.setStatus("connected");
    } else if (message.type === "link") {
      if (message.app === "unavailable") {
        this._hello = null;
        this.setStatus("app-unavailable");
      }
    }
    for (const listener of [...this.listeners]) listener(message);
  }

  private setStatus(status: LinkStatus): void {
    if (status === this._status) return;
    this._status = status;
    for (const listener of [...this.statusListeners]) listener(status);
  }
}
