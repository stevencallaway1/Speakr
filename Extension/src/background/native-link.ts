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

const HANDSHAKE_TIMEOUT_MS = 5000;
const MIN_RETRY_MS = 500;
const MAX_RETRY_MS = 15_000;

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
  private handshake: ReturnType<typeof setTimeout> | undefined;
  private retry: ReturnType<typeof setTimeout> | undefined;
  private retryDelay = MIN_RETRY_MS;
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

  /** An explicit local read can open the link without enabling automatic reconnect. */
  connect(onDemand = false): void {
    if (this.port || (!this.enabled && !onDemand)) return;
    clearTimeout(this.retry);
    let port: chrome.runtime.Port;
    try {
      port = chrome.runtime.connectNative(BRIDGE_HOST_NAME);
    } catch (err) {
      this.lostPort(String(err));
      return;
    }
    this.port = port;
    this.setStatus("connecting");
    port.onMessage.addListener((message: FromApp) => {
      if (this.port === port) this.handle(message);
    });
    port.onDisconnect.addListener(() => {
      const message = chrome.runtime.lastError?.message ?? "";
      if (this.port === port) this.lostPort(message);
    });
    this.waitForHandshake(port);
    this.send({ type: "hello", protocol: BRIDGE_PROTOCOL_VERSION, client: "speakr-extension", version: this.version });
  }

  disconnect(): void {
    clearTimeout(this.retry);
    this.retryDelay = MIN_RETRY_MS;
    this.closePort();
    this.setStatus("off");
  }

  send(message: ToApp): boolean {
    const port = this.port;
    if (!port) return false;
    try {
      port.postMessage(message);
      return true;
    } catch (err) {
      this.lostPort(String(err));
      return false;
    }
  }

  private closePort(): void {
    clearTimeout(this.handshake);
    const port = this.port;
    this.port = null;
    this._hello = null;
    port?.disconnect();
  }

  private lostPort(message: string): void {
    this.closePort();
    this.lastError = message;
    this.setStatus(/not found|forbidden/i.test(message) ? "not-installed" : "error");
    this.scheduleRetry();
  }

  private scheduleRetry(): void {
    clearTimeout(this.retry);
    if (!this.enabled) return;
    this.retry = setTimeout(() => this.connect(), this.retryDelay);
    this.retryDelay = Math.min(this.retryDelay * 2, MAX_RETRY_MS);
  }

  private waitForHandshake(port: chrome.runtime.Port): void {
    clearTimeout(this.handshake);
    this.handshake = setTimeout(() => {
      if (this.port === port) this.lostPort("The native host didn't answer.");
    }, HANDSHAKE_TIMEOUT_MS);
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
  async ready(timeoutMs: number, onDemand = false): Promise<Hello | null> {
    if (this._hello) return this._hello;
    if (!this.port) this.connect(onDemand);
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
      clearTimeout(this.handshake);
      this.retryDelay = MIN_RETRY_MS;
      this.lastError = "";
      this._hello = message;
      this.setStatus("connected");
    } else if (message.type === "link") {
      if (message.app === "unavailable") {
        const hadApp = this._hello !== null;
        clearTimeout(this.handshake);
        this._hello = null;
        this.setStatus("app-unavailable");
        if (hadApp) {
          // Chrome resolves the current manifest on a new port. An old host
          // can outlive its app bundle when the app is replaced.
          this.closePort();
          this.scheduleRetry();
        }
      } else if (!this._hello && this.port) {
        this.waitForHandshake(this.port);
        this.setStatus("connecting");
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
