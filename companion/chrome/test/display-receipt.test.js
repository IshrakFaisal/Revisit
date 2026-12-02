import test from "node:test";
import assert from "node:assert/strict";
import { setImmediate as nextTurn } from "node:timers/promises";
import { showBrowserReminder, trackDisplayOffer } from "../browser-reminder.js";

const host = "com.revisit.context";
const offer = { status: "reminder", url: "https://example.org/saved" };
const uuid = n => "a0b1c2d3-e4f5-4a6b-8c7d-" + n.toString(16).padStart(12, "0");
const event = n => ({ version: 1, target: "x", eventId: uuid(n), visitId: uuid(100 + n), occurredAt: Date.now() });
const page = (url, tabId = 1) => ({ url, tabId, active: true, focused: true, minimized: false, incognito: false });
const expectedReceipt = (arrival, outcome) => ({
  version: 1, kind: "displayReceipt", eventId: arrival.eventId, visitId: arrival.visitId, outcome,
});

function fixture() {
  const data = {}, listeners = {}, arrivals = [], receipts = [], prompts = [], statuses = [];
  const state = {
    current: page("https://example.org/"),
    reply: async () => offer,
    display: async () => true,
    accept: async () => ({ status: "accepted" }),
  };
  const signal = name => ({ addListener(fn) { (listeners[name] ??= []).push(fn); } });
  const session = {
    async get(keys) {
      const result = {};
      for (const key of [].concat(keys ?? Object.keys(data))) {
        if (Object.hasOwn(data, key)) result[key] = structuredClone(data[key]);
      }
      return result;
    },
    async set(values) {
      Object.assign(data, structuredClone(values));
      if (Object.hasOwn(values, "status")) statuses.push(values.status);
    },
    async remove(keys) { for (const key of [].concat(keys)) delete data[key]; },
  };
  const api = {
    storage: { session },
    windows: { getLastFocused: async () => ({ id: 1, focused: true, state: "normal" }), onFocusChanged: signal("focus") },
    tabs: {
      query: async () => [{ ...state.current, id: state.current.tabId }],
      onActivated: signal("activate"), onUpdated: signal("update"), onRemoved: signal("remove"),
      sendMessage: async (tabId, message, options) => {
        assert.deepEqual(options, { frameId: 0 });
        if (message.kind === "revisitReminderReady") return true;
        assert.equal(message.kind, "revisitReminder");
        prompts.push({ tabId, message });
        return state.display(tabId, message);
      },
    },
    permissions: { contains: async () => true, onAdded: signal("grant"), onRemoved: signal("revoke") },
    contextMenus: { onClicked: signal("menu") },
    runtime: {
      onInstalled: signal("install"), onStartup: signal("startup"), onMessage: signal("message"),
      sendNativeMessage: async (targetHost, message) => {
        assert.equal(targetHost, host);
        if (message.kind === "displayReceipt") {
          receipts.push(structuredClone(message));
          return state.accept(message);
        }
        arrivals.push(structuredClone(message));
        return state.reply(message);
      },
    },
  };
  return { api, state, data, listeners, arrivals, receipts, prompts, statuses };
}

async function startWorker(t, f, name) {
  t.mock.timers.enable({ apis: ["Date", "setTimeout"], now: 1700000000000 });
  globalThis.chrome = f.api;
  t.after(() => { delete globalThis.chrome; t.mock.timers.reset(); });
  await import("../worker.js?receipt-test=" + name);
  await nextTurn();
}

test("only the popup can open a chooser in its granted foreground social tab without an arrival or receipt", async t => {
  const f = fixture();
  const popup = { id: "revisit", url: "chrome-extension://revisit/popup.html" };
  f.api.runtime.id = popup.id;
  f.api.runtime.getURL = path => "chrome-extension://revisit/" + path;
  f.state.current = page("https://x.com/home", 12);
  await startWorker(t, f, "toolbar");
  const initial = structuredClone(f.data);
  const requests = [];
  let result = true;
  f.api.tabs.sendMessage = async (id, message, options) => {
    requests.push({ id, message, options });
    if (result instanceof Error) throw result;
    return result;
  };
  function browse(sender = popup, tabId = 12, target = "x") {
    return new Promise(resolve => {
      if (!f.listeners.message[0]({ kind: "showSiteBookmarks", tabId, target }, sender, resolve)) resolve(undefined);
    });
  }
  for (const sender of [{ ...popup, id: "other" }, { ...popup, tab: { id: 12 } }, { ...popup, url: "https://x.com/" }]) {
    assert.equal(await browse(sender), undefined);
  }
  assert.deepEqual(await browse(popup, 13), { status: "unavailable" });
  assert.deepEqual(await browse(popup, 12, "facebook"), { status: "unavailable" });
  f.api.permissions.contains = async () => false;
  assert.deepEqual(await browse(), { status: "unavailable" });
  f.api.permissions.contains = async () => true;
  for (const url of ["https://github.com/", "https://example.org/"]) {
    f.state.current = page(url, 12);
    assert.deepEqual(await browse(), { status: "unavailable" });
  }
  f.state.current = { ...page("https://x.com/home", 12), incognito: true };
  assert.deepEqual(await browse(), { status: "unavailable" });
  assert.equal(requests.length, 0);
  for (const [target, url] of [["facebook", "https://www.facebook.com/"], ["x", "https://x.com/home"]]) {
    f.state.current = page(url, 12);
    assert.deepEqual(await browse(popup, 12, target), { status: "opened" });
    assert.deepEqual(requests.at(-1), { id: 12, message: { kind: "revisitBrowseBookmarks", page: url }, options: { frameId: 0 } });
  }
  result = false;
  assert.deepEqual(await browse(), { status: "busy" });
  result = Error("No receiving end");
  assert.deepEqual(await browse(), { status: "refresh_page" });
  assert.deepEqual(f.data, initial);
  assert.equal(f.arrivals.length, 0);
  assert.equal(f.receipts.length, 0);
});

test("the worker advertises receiptProtocol 1 and reports the displayed X and Facebook offers", async t => {
  const f = fixture();
  await startWorker(t, f, "social");
  for (const [site, url] of [["x", "https://x.com/home"], ["facebook", "https://www.facebook.com/"]]) {
    f.state.current = page(url);
    f.listeners.activate[0]();
    await nextTurn();
    t.mock.timers.tick(2000);
    await nextTurn();
    const arrival = f.arrivals.at(-1);
    assert.equal(arrival.target, site);
    assert.equal(arrival.version, 2);
    assert.equal(arrival.receiptProtocol, 1);
    assert.deepEqual(f.receipts.at(-1), expectedReceipt(arrival, "displayed"));
  }
  assert.equal(f.prompts.length, 2);
  assert.equal(f.arrivals.length, 2);
  assert.equal(f.receipts.length, 2);
});

function onX() {
  const f = fixture();
  f.state.current = page("https://x.com/home");
  return f;
}

function show(f, arrival = event(1)) {
  return showBrowserReminder(f.api, host, arrival, f.state.current, () => f.state.current);
}

test("interleaved offers confirm only the original request IDs, even with replies in reverse order", async () => {
  const f = onX();
  const first = event(1), second = event(2);
  const firstPage = f.state.current;
  const firstReply = Promise.withResolvers();
  const firstDisplay = Promise.withResolvers(), secondDisplay = Promise.withResolvers();
  f.state.reply = request => request.eventId === first.eventId ? firstReply.promise : offer;
  f.state.display = tabId => tabId === firstPage.tabId ? firstDisplay.promise : secondDisplay.promise;

  const checkingFirst = show(f, first);
  await nextTurn();
  f.state.current = page("https://x.com/explore", 2);
  const checkingSecond = show(f, second);
  await nextTurn();
  f.state.current = firstPage;
  firstReply.resolve(offer);
  await nextTurn();
  assert.deepEqual(f.arrivals.map(a => a.eventId), [first.eventId, second.eventId]);
  assert.deepEqual(f.prompts.map(p => p.tabId), [2, 1]);
  assert.equal(f.receipts.length, 0, "offering or requesting display does not confirm it");
  assert.ok(!JSON.stringify(f.data).includes("https://"), "pending receipts store no URLs");

  secondDisplay.resolve(false);
  await checkingSecond;
  await nextTurn();
  firstDisplay.resolve(true);
  await checkingFirst;
  await nextTurn();
  assert.deepEqual(f.receipts, [
    expectedReceipt(second, "failed"), expectedReceipt(first, "displayed"),
  ]);
});

test("absent, suppressed, erroneous and malformed offers never produce a prompt or receipt", async () => {
  const f = onX();
  for (const reply of [undefined, null, { status: "no_reminder" }, { status: "busy" },
    { status: "reminder" }, { status: "reminder", url: "javascript:void(0)" }]) {
    f.state.reply = async () => reply;
    await show(f);
  }
  f.state.reply = async () => { throw Error("arrival transport unavailable"); };
  await assert.rejects(show(f), /arrival transport unavailable/);
  await nextTurn();
  assert.deepEqual(f.prompts, []);
  assert.deepEqual(f.receipts, []);
  assert.deepEqual(Object.keys(f.data), ["status"]);
});

test("navigation before dispatch confirms failure once without messaging the new page", async () => {
  const f = onX();
  const arrival = event(1);
  f.state.reply = async () => {
    f.state.current = page("https://example.org/");
    return offer;
  };
  await show(f, arrival);
  await nextTurn();
  assert.deepEqual(f.prompts, []);
  assert.deepEqual(f.receipts, [expectedReceipt(arrival, "failed")]);
});

test("a missing, non-boolean or rejected page response leaves the outcome unknown", async () => {
  const f = onX();
  for (const response of [undefined, null, "true", { displayed: true }, Error("page port closed")]) {
    f.state.display = async () => {
      if (response instanceof Error) throw response;
      return response;
    };
    await show(f);
    await nextTurn();
    assert.deepEqual(Object.keys(f.data), ["status"]);
  }
  assert.equal(f.prompts.length, 5);
  assert.deepEqual(f.receipts, []);
  assert.ok(f.statuses.every(status => status === "Revisit could not confirm whether the page showed the reminder."));
});

test("losing the focused tab before display gives no receipt without a confirmed navigation", async () => {
  const f = onX();
  f.state.reply = async () => { f.state.current = null; return offer; };
  await show(f);
  await nextTurn();
  assert.deepEqual(f.prompts, []);
  assert.deepEqual(f.receipts, []);
});

test("duplicate display confirmations consume the stored pair and send exactly one receipt", async () => {
  const f = onX();
  const arrival = event(1);
  const ack = Promise.withResolvers();
  const finish = await trackDisplayOffer(f.api, host, arrival);
  assert.ok(JSON.stringify(f.data).includes(arrival.eventId));
  assert.ok(JSON.stringify(f.data).includes(arrival.visitId));
  f.state.accept = () => {
    assert.deepEqual(Object.keys(f.data), [], "consume the pending pair before native I/O");
    return ack.promise;
  };
  finish(true);
  finish(true);
  finish(false);
  await nextTurn();
  assert.deepEqual(f.receipts, [expectedReceipt(arrival, "displayed")]);
  ack.resolve({ status: "accepted" });
  await nextTurn();
  finish(true);
  await nextTurn();
  assert.equal(f.receipts.length, 1);
  assert.deepEqual(f.statuses, ["Reminder shown on the site."]);
});

test("a slow or broken receipt transport leaves the prompt displayed and records one warning", async () => {
  for (const result of [Error("disconnected"), { status: "invalid_event" }, undefined]) {
    const f = onX();
    let visible = false;
    const ack = Promise.withResolvers();
    f.state.display = async () => { visible = true; return true; };
    f.state.accept = () => ack.promise;
    const returned = await Promise.race([show(f).then(() => true), nextTurn().then(() => false)]);
    assert.equal(returned, true, "page handling must finish independently of the receipt transport");
    await nextTurn();
    assert.equal(visible, true);
    assert.equal(f.receipts.length, 1);
    if (result instanceof Error) ack.reject(result);
    else ack.resolve(result);
    await nextTurn();
    assert.deepEqual(f.statuses, ["Prompt shown, but Revisit could not confirm it. Update the desktop app."]);
    assert.equal(visible, true);
    assert.equal(f.prompts.length, 1);
    assert.equal(f.receipts.length, 1);
  }
});

test("failure to persist or consume the pending pair cannot send a receipt or hide the prompt", async () => {
  for (const failure of ["store", "consume"]) {
    const f = onX();
    const session = f.api.storage.session;
    if (failure === "store") {
      const set = session.set;
      session.set = values => {
        if (!Object.hasOwn(values, "status")) throw Error("session storage unavailable");
        return set(values);
      };
    } else {
      session.remove = async () => { throw Error("session storage unavailable"); };
    }
    await show(f);
    await nextTurn();
    assert.equal(f.prompts.length, 1);
    assert.deepEqual(f.receipts, []);
    assert.deepEqual(f.statuses, ["Prompt shown, but Revisit could not confirm it. Update the desktop app."]);
  }
});

test("a worker restart discards orphaned IDs and a late confirmation cannot use the next visit's IDs", async t => {
  const f = fixture();
  const firstDisplay = Promise.withResolvers();
  f.state.display = () => firstDisplay.promise;
  await startWorker(t, f, "before-restart");
  async function activate(url) {
    f.state.current = page(url);
    f.listeners.activate[0]();
    await nextTurn();
  }
  await activate("https://x.com/home");
  t.mock.timers.tick(2000);
  await nextTurn();
  const first = f.arrivals[0];
  assert.equal(f.prompts.length, 1);
  assert.ok(JSON.stringify(f.data).includes(first.eventId), "pair present while display is pending");
  assert.equal(f.data.visit.attempted, true);

  for (const key of Object.keys(f.listeners)) delete f.listeners[key];
  await import("../worker.js?receipt-test=after-restart");
  await nextTurn();
  assert.ok(!JSON.stringify(f.data).includes(first.eventId));
  assert.deepEqual(f.receipts, []);
  assert.equal(f.arrivals.length, 1, "restarting on the same page must not replay the arrival");

  f.state.display = async () => true;
  await activate("https://example.org/");
  await activate("https://x.com/home");
  t.mock.timers.tick(2000);
  await nextTurn();
  assert.equal(f.arrivals.length, 2);
  assert.notEqual(first.eventId, f.arrivals[1].eventId);
  const secondReceipt = expectedReceipt(f.arrivals[1], "displayed");
  assert.deepEqual(f.receipts, [secondReceipt]);
  firstDisplay.resolve(true);
  await nextTurn();
  assert.deepEqual(f.receipts, [secondReceipt]);
});
