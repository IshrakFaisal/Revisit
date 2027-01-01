import { HOSTS, supportedSite } from "./context.js";
import { sendCapture } from "./capture.js";

const browseButton = document.querySelector("#show-bookmarks");
const browseStatus = document.querySelector("#browse-status");
let browseRequest;

async function refresh() {
  const granted = await chrome.permissions.getAll();
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  const site = supportedSite(tab?.url);
  const social = tab?.incognito === false && ["x", "facebook"].includes(site?.source);
  browseRequest = social && Number.isInteger(tab.id) && granted.origins?.includes(site.origin)
    ? { kind: "showSiteBookmarks", tabId: tab.id, target: site.source } : null;
  browseButton.disabled = !browseRequest;
  browseStatus.textContent = !social ? "Open X or Facebook to browse saved posts." :
    browseButton.disabled ? "Enable site access to browse saved posts here." : "";
  const enabledCount = HOSTS.filter(origin => granted.origins?.includes(origin)).length;
  document.querySelector("#permission").textContent = enabledCount === HOSTS.length ? "Site access enabled. Leave this site, then return for two seconds." : `Site access enabled for ${enabledCount} of ${HOSTS.length} supported origins. Automatic detection works only on granted origins.`;
  const { status, captureStatus } = await chrome.storage.session.get(["status", "captureStatus"]);
  document.querySelector("#status").textContent = status ?? "No delivery attempted this browser session.";
  document.querySelector("#capture-status").textContent = captureStatus ?? "Save the current page, or use its permalink's right-click menu.";
}

browseButton.addEventListener("click", async () => {
  if (browseButton.disabled) return;
  browseButton.disabled = true;
  try {
    const reply = await chrome.runtime.sendMessage(browseRequest);
    if (reply?.status === "opened") {
      window.close();
      return;
    }
    browseStatus.textContent = reply?.status === "busy"
      ? "Finish the open Revisit prompt, then try again."
      : reply?.status === "unavailable"
        ? "Open a supported X or Facebook tab with site access enabled."
        : "Refresh this page, then try again.";
  } catch {
    browseStatus.textContent = "Reopen the Revisit extension and try again.";
  } finally {
    browseButton.disabled = false;
  }
});

document.querySelector("#save").addEventListener("click", async () => {
  const button = document.querySelector("#save");
  button.disabled = true;
  try {
    const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
    const captureStatus = await sendCapture(chrome, { url: tab?.url, incognito: tab?.incognito !== false });
    await chrome.storage.session.set({ captureStatus });
    await refresh();
  } finally {
    button.disabled = false;
  }
});
document.querySelector("#enable").addEventListener("click", async () => {
  await chrome.permissions.request({ origins: HOSTS });
  await refresh();
});
document.querySelector("#disable").addEventListener("click", async () => {
  await chrome.permissions.remove({ origins: HOSTS });
  await refresh();
});
await refresh();
