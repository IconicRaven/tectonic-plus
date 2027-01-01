// Tectonic+ online. One small server for everyone.
//
// What it keeps: a friend code, a scrambled key and a name for each player, and who is friends with who.
// What it only passes along, and never saves: invitations, addresses, and what two games say to each
// other when they can't reach each other directly.
//
// POST /new    the name                      -> ok <code> <key>
// POST /go     commands, one on each line    -> what's new, one on each line
// Every line is words with a tab between them, each written like in a web address.
import { DurableObject } from "cloudflare:workers";

const AWAY = 75_000;        // Not heard from in this long: not online
const HOLD = 25;            // Seconds an answer may wait for something new
const MOST_FRIENDS = 50;
const MOST_WAITING = 400;   // Messages kept for somebody who's slow to pick them up
const BIGGEST = 200_000;
const KINDS = new Set(["invite", "yes", "no", "stop", "where", "path", "data"]);

const line = (...words) => words.map((one) => encodeURIComponent(String(one))).join("\t");
const words = (text) => text.split("\t").map((one) => { try { return decodeURIComponent(one); } catch { return ""; } });
const clean = (text, most) => String(text || "").replace(/[\x00-\x1f\x7f\\<>]/g, "").trim().slice(0, most);

async function scramble(text) {
  const bytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(bytes)].map((one) => one.toString(16).padStart(2, "0")).join("");
}

export default {
  async fetch(request, env) {
    if (request.method !== "POST") return new Response("Tectonic+ online is running.\n");
    if (Number(request.headers.get("content-length") || 0) > BIGGEST) return new Response("too big", { status: 413 });
    return env.LOBBY.get(env.LOBBY.idFromName("everyone")).fetch(request);
  },
};

export class Lobby extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS player (code TEXT PRIMARY KEY, lock TEXT NOT NULL, name TEXT NOT NULL, since INTEGER NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS friend (mine TEXT NOT NULL, theirs TEXT NOT NULL, state TEXT NOT NULL, PRIMARY KEY (mine, theirs))");
    this.here = new Map();     // code -> what's known while they're playing
    this.joined = new Map();   // address -> [how many new codes, since when]
  }

  one(query, ...rest) { return this.sql.exec(query, ...rest).toArray()[0]; }

  async fetch(request) {
    const url = new URL(request.url);
    const body = await request.text();
    if (body.length > BIGGEST) return new Response("too big", { status: 413 });
    if (url.pathname === "/new") return this.join(request, body);
    if (url.pathname === "/go") return this.go(request, body);
    return new Response("no", { status: 404 });
  }

  // A new friend code. The key is only ever said once, here
  async join(request, name) {
    const from = request.headers.get("cf-connecting-ip") || "?";
    const now = Date.now();
    const seen = this.joined.get(from);
    const count = seen && now - seen[1] < 86_400_000 ? seen[0] + 1 : 1;
    if (count > 10) return new Response(line("busy"), { status: 429 });
    this.joined.set(from, [count, count === 1 ? now : seen[1]]);
    const key = [...crypto.getRandomValues(new Uint8Array(24))].map((one) => one.toString(16).padStart(2, "0")).join("");
    const lock = await scramble(key);
    let code;
    do {
      code = [...crypto.getRandomValues(new Uint32Array(3))].map((one) => String(one % 10_000).padStart(4, "0")).join("");
    } while (this.one("SELECT 1 FROM player WHERE code = ?", code));
    this.sql.exec("INSERT INTO player VALUES (?, ?, ?, ?)", code, lock, clean(name, 15) || "Trainer", now);
    return new Response(line("ok", code, key));
  }

  async go(request, body) {
    const code = request.headers.get("x-code") || "";
    const lock = await scramble(request.headers.get("x-key") || "");
    const player = this.one("SELECT lock, name FROM player WHERE code = ?", code);
    if (!player || player.lock !== lock) return new Response(line("who"), { status: 403 });
    const lines = body.split("\n").filter(Boolean).map(words);
    const [, session, name, version, doing, got, hold, list] = lines[0] && lines[0][0] === "hello" ? lines.shift() : [];
    if (!session) return new Response(line("what"), { status: 400 });
    let me = this.here.get(code);
    if (!me || me.session !== session) {   // Just started playing, or playing on another Deck now
      if (me && me.wake) me.wake();
      me = { session, count: 0, done: 0, box: [], wake: null };
      this.here.set(code, me);
    }
    me.heard = Date.now();
    me.version = clean(version, 20);
    me.doing = clean(doing, 12);
    me.name = clean(name, 15) || player.name;
    if (me.name !== player.name) this.sql.exec("UPDATE player SET name = ? WHERE code = ?", me.name, code);
    const last = Number(got) || 0;
    me.box = me.box.filter((one) => one[0] > last);   // What they have by now
    const said = [];
    for (const [what, number, ...rest] of lines) {
      const at = Number(number) || 0;
      if (at <= me.done) continue;   // Said twice, as the first answer got lost on the way
      me.done = at;
      const answer = this.hear(code, me, what, rest);
      if (answer) said.push(line(what, at, answer));
    }
    const wait = Math.min(Number(hold) || 0, HOLD);
    if (wait > 0 && !said.length && !me.box.length) {
      if (me.wake) me.wake();
      await new Promise((done) => {
        const late = setTimeout(done, wait * 1000);
        me.wake = () => { clearTimeout(late); done(); };
      });
      me.wake = null;
      me.heard = Date.now();
    }
    const out = said.concat(me.box.slice(0, 60).map(([at, from, kind, text]) => line("from", at, from, kind, text)));
    if (list === "1") out.push(...this.friends(code), line("end"));
    return new Response(out.join("\n"));
  }

  friends(code) {
    const now = Date.now();
    const rows = this.sql.exec("SELECT theirs, state, name FROM friend JOIN player ON code = theirs WHERE mine = ?", code).toArray();
    return rows.map(({ theirs, state, name }) => {
      const one = this.here.get(theirs);
      const on = state === "yes" && one && now - one.heard < AWAY;
      return line("friend", theirs, state, name, on ? "1" : "0", on ? one.version : "", on ? one.doing : "");
    });
  }

  state(mine, theirs) { return this.one("SELECT state FROM friend WHERE mine = ? AND theirs = ?", mine, theirs)?.state; }
  put(mine, theirs, state) { this.sql.exec("INSERT OR REPLACE INTO friend VALUES (?, ?, ?)", mine, theirs, state); }
  drop(mine, theirs) { this.sql.exec("DELETE FROM friend WHERE (mine = ? AND theirs = ?) OR (mine = ? AND theirs = ?)", mine, theirs, theirs, mine); }

  hear(code, me, what, rest) {
    const [to] = rest;
    const state = this.state(code, to || "");
    switch (what) {
      case "add":
        if (to === code) return "self";
        if (!this.one("SELECT 1 FROM player WHERE code = ?", to)) return "nobody";
        if (state === "yes") return "already";
        if (state === "asks") { this.put(code, to, "yes"); this.put(to, code, "yes"); this.tell(to, code, "friends", ""); return "friends"; }
        if (this.one("SELECT COUNT(*) AS n FROM friend WHERE mine = ?", code).n >= MOST_FRIENDS) return "full";
        if (this.one("SELECT COUNT(*) AS n FROM friend WHERE mine = ?", to).n >= MOST_FRIENDS) return "full";
        this.put(code, to, "asked");
        this.put(to, code, "asks");
        this.tell(to, code, "friends", "");
        return "asked";
      case "drop":
        this.drop(code, to);
        this.tell(to, code, "friends", "");
        return "ok";
      case "send": {   // Only between friends
        const [, kind, text] = rest;
        if (state !== "yes" || !KINDS.has(kind)) return "no";
        const one = this.here.get(to);
        if (!one || Date.now() - one.heard > AWAY) return "away";
        return this.tell(to, code, kind, text || "") ? null : "full";
      }
      default: return "what";
    }
  }

  tell(to, from, kind, text) {
    const one = this.here.get(to);
    if (!one || one.box.length >= MOST_WAITING) return false;
    one.box.push([++one.count, from, kind, text]);
    if (one.wake) one.wake();
    return true;
  }
}
