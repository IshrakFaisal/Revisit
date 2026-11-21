import { contextOf } from "./context.js";

const pendingPrefix = "pendingDisplay:";

export async function discardAbandonedDisplays(session) {
  // A new worker cannot receive a previous worker's tabs.sendMessage response.
  const keys = Object.keys(await session.get(null)).filter(key => key.startsWith(pendingPrefix));
  if (keys.length) await session.remove(keys);
}

function validOfferUrl(value) {
  if (typeof value !== "string") return false;
  try {
    const url = new URL(value);
    return ["http:", "https:"].includes(url.protocol) && !url.username && !url.password;
  } catch {
    return false;
  }
}

export async function trackDisplayOffer(api, host, { eventId, visitId }) {
  const session = api.storage.session;
  const key = pendingPrefix + eventId;
  let stored = false;
  try {
    await session.set({ [key]: visitId });
    stored = true;
  } catch {
    // The page can still show the prompt when its receipt cannot be tracked.
  }

  let finished = false;
  return function finish(shown) {
    if (finished) return;
    finished = true;
    void report(shown).catch(() => console.warn("Revisit could not save the prompt delivery status."));
  };

  async function report(shown) {
    let status = "Revisit could not confirm whether the page showed the reminder.";
    if (shown === true) status = "Prompt shown, but Revisit could not confirm it. Update the desktop app.";
    if (shown === false) status = "Prompt was not shown, and Revisit could not confirm that. Update the desktop app.";
    if (stored) {
      try {
        if ((await session.get(key))[key] !== visitId) return;
        // Consume the exact pair before native I/O. Never replay an uncertain send.
        await session.remove(key);
        if (shown === true || shown === false) {
          const outcome = shown ? "displayed" : "failed";
          const reply = await api.runtime.sendNativeMessage(host, { version: 1, kind: "displayReceipt", eventId, visitId, outcome });
          if (reply?.status === "accepted") {
            status = shown ? "Reminder shown on the site." : "The reminder was not shown on the site.";
          }
        }
      } catch {
        // Keep the unconfirmed status. Receipt delivery never retries or changes the page.
      }
    }
    await session.set({ status });
  }
}

export async function showBrowserReminder(api, host, event, current, snapshot) {
  const { tabId, url } = current;
  const samePage = latest => latest?.tabId === tabId && latest.url === url && contextOf(latest) === event.target;
  if (!samePage(await snapshot())) return;
  const arrival = { ...event, version: 2, receiptProtocol: 1 };
  const reply = await api.runtime.sendNativeMessage(host, arrival);
  if (reply?.status !== "reminder" || !validOfferUrl(reply.url)) {
    let status = `Receiver: ${reply?.status ?? "invalid response"}`;
    if (reply?.status === "no_reminder") status = "No saved item was eligible on this visit.";
    if (reply?.status === "reminder") status = "Revisit returned an invalid reminder offer.";
    await api.storage.session.set({ status });
    return;
  }

  const finish = await trackDisplayOffer(api, host, arrival);
  let shown;
  try {
    const latest = await snapshot();
    if (Number.isInteger(latest?.tabId)) {
      shown = samePage(latest)
        ? await api.tabs.sendMessage(tabId, { kind: "revisitReminder", url: reply.url, page: url }, { frameId: 0 })
        : false;
    }
  } catch {
    // A missing page response is ambiguous: the prompt may already be visible.
  }
  finish(shown);
}
