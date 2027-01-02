// Tectonic+ online. One small server for everyone.
//
// What it keeps: a friend code, a scrambled key and a name for each player, and who is friends with who.
// Mail until it's been picked up, Pokémon waiting for a Wonder Trade, trainers put on the Trainer Board, and
// tournaments for two weeks.
// What it only passes along, and never saves: invitations, addresses, battles being watched, and what two
// games say to each other when they can't reach each other directly.
//
// POST /new    the name                      -> ok <code> <key>
// POST /go     commands, one on each line    -> what's new, one on each line
// Every line is words with a tab between them, each written like in a web address.
import { DurableObject } from "cloudflare:workers";

const AWAY = 75_000;        // Not heard from in this long: not online
const HOLD = 25;            // Seconds an answer may wait for something new
const MOST_FRIENDS = 50;
const MOST_WAITING = 400;   // Messages kept for somebody who's slow to pick them up
const BIGGEST = 400_000;
const MOST_MAIL = 40;       // For one player, still to be picked up
const MOST_POSTED = 5;      // Trainers one player can have on the board
const MOST_SHOWN = 3000;    // Messages in a battle that's being watched
const DAY = 86_400_000;
const KINDS = new Set(["invite", "yes", "no", "stop", "where", "path", "data", "home"]);
const RUDE = /fuck|shit|cunt|nigg|fagg|rape|nazi|hitler|porn|penis|vagina|dick|cock|pussy|bitch|slut|whore|retard|kys/i;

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
    this.sql.exec("CREATE TABLE IF NOT EXISTS mail (id TEXT PRIMARY KEY, whose TEXT NOT NULL, sender TEXT NOT NULL, name TEXT NOT NULL, kind TEXT NOT NULL, body TEXT NOT NULL, at INTEGER NOT NULL)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS mail_whose ON mail (whose)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS done (id TEXT PRIMARY KEY, how TEXT NOT NULL, at INTEGER NOT NULL)");   // So nothing counts twice
    this.sql.exec("CREATE TABLE IF NOT EXISTS wonder (id TEXT PRIMARY KEY, code TEXT NOT NULL, name TEXT NOT NULL, version TEXT NOT NULL, body TEXT NOT NULL, at INTEGER NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS trainer (id TEXT PRIMARY KEY, code TEXT NOT NULL, author TEXT NOT NULL, name TEXT NOT NULL, version TEXT NOT NULL, team TEXT NOT NULL, body TEXT NOT NULL, at INTEGER NOT NULL, plays INTEGER NOT NULL DEFAULT 0, wins INTEGER NOT NULL DEFAULT 0)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS report (id TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY (id, code))");
    this.sql.exec("CREATE TABLE IF NOT EXISTS cup (id TEXT PRIMARY KEY, body TEXT NOT NULL, at INTEGER NOT NULL)");
    this.cups = new Map(this.sql.exec("SELECT id, body FROM cup WHERE at > ?", Date.now() - 14 * DAY).toArray().map((one) => [one.id, JSON.parse(one.body)]));
    this.shows = new Map();    // code -> a battle that can be watched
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
      me = { session, count: 0, done: 0, box: [], wake: null, told: new Map() };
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
      if (Array.isArray(answer)) said.push(line("page", at, answer.join("\n")));
      else if (answer) said.push(line(what, at, answer));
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
    if (list === "1") out.push(...this.mail(code, me), ...this.friends(code), line("end"));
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

  // A few at a time, and not again right away. It stays here until their game has it saved
  mail(code, me) {
    const rows = this.sql.exec("SELECT id, sender, name, kind, body FROM mail WHERE whose = ? ORDER BY at LIMIT ?", code, MOST_MAIL + 20).toArray();
    return rows.filter((one) => !(Date.now() - me.told.get(one.id) < 300_000)).slice(0, 8).map((one) => { me.told.set(one.id, Date.now()); return line("post", one.id, one.sender, one.name, one.kind, one.body); });
  }

  post(id, whose, sender, name, kind, body) {
    this.sql.exec("INSERT OR IGNORE INTO mail VALUES (?, ?, ?, ?, ?, ?, ?)", id, whose, sender, name, kind, body, Date.now());
    this.tell(whose, sender, "friends", "");
  }

  finish(id, how) {
    this.sql.exec("INSERT OR REPLACE INTO done VALUES (?, ?, ?)", id, how, Date.now());
    if (Math.random() < 0.02) this.sql.exec("DELETE FROM done WHERE at < ?", Date.now() - 90 * DAY);
  }

  //--- Tournaments

  keep(cup) { this.sql.exec("INSERT OR REPLACE INTO cup VALUES (?, ?, ?)", cup.id, JSON.stringify(cup), cup.at); this.stir(cup); }
  stir(cup, but) { for (const one of cup.seats) if (one.code !== but) this.tell(one.code, cup.host, "cup", cup.id); }
  cupOf(code) { return [...this.cups.values()].filter((cup) => !cup.over && Date.now() - cup.at < 14 * DAY && cup.seats.some((one) => one.code === code)).pop(); }
  rivals(mine, theirs) { const cup = this.cupOf(mine); return Boolean(cup && cup.rounds.length && cup.seats.some((one) => one.code === theirs)); }

  // Who won goes on to the next round. An empty seat always loses
  settle(cup) {
    for (;;) {
      const now = cup.rounds[cup.rounds.length - 1];
      for (const match of now) {
        if (match.won) continue;
        if (!match.b) match.won = match.a;
        else if (!match.a) match.won = match.b;
        else {
          const said = match.said;
          if (said[match.a] && said[match.a] === said[match.b]) match.won = said[match.a];
          else if (said[match.a] === match.b) match.won = match.b;   // Nobody says they lost when they didn't
          else if (said[match.b] === match.a) match.won = match.a;
          else if (said.at && Date.now() - said.at > 90_000) match.won = said[match.a] || said[match.b];
        }
      }
      if (now.some((match) => !match.won)) return;
      if (now.length === 1) { cup.over = true; cup.won = now[0].won; return; }
      const next = [];
      for (let i = 0; i < now.length; i += 2) next.push({ a: now[i].won, b: now[i + 1].won, said: {} });
      cup.rounds.push(next);
    }
  }

  cup(code, me, what, rest) {
    const [id, ...more] = rest;
    if (what === "cup-mine") return this.cupOf(code)?.id || "none";
    if (what === "cup-new") {
      const [size, format, even] = rest;
      if (this.cupOf(code)) return "already";
      const cup = { id: crypto.randomUUID().slice(0, 8), host: code, size: size === "8" ? 8 : 4, format: Math.min(Number(format) || 0, 2), even: even === "1", at: Date.now(), seats: [{ code, name: me.name }], asked: [], rounds: [], over: false, won: null };
      this.cups.set(cup.id, cup);
      this.keep(cup);
      return cup.id;
    }
    const cup = this.cups.get(id);
    if (!cup) return "gone";
    const seat = cup.seats.find((one) => one.code === code);
    const host = cup.host === code;
    switch (what) {
      case "cup-see": {
        if (!seat && !cup.asked.includes(code)) return "gone";
        if (cup.rounds.length && !cup.over) { const before = JSON.stringify(cup.rounds); this.settle(cup); if (before !== JSON.stringify(cup.rounds) || cup.over) this.keep(cup); }
        const now = Date.now();
        return [line("cup", cup.id, cup.host, cup.size, cup.format, cup.even ? 1 : 0, cup.rounds.length ? 1 : 0, cup.won || ""),
          ...cup.seats.map((one) => { const at = this.here.get(one.code); return line("seat", one.code, one.name, at && now - at.heard < AWAY ? 1 : 0, this.shows.has(one.code) ? 1 : 0); }),
          ...cup.rounds.flatMap((round, r) => round.map((match, n) => line("match", r, n, match.a || "", match.b || "", match.won || "", match.said[code] ? 1 : 0)))];
      }
      case "cup-ask": {
        const [to] = more;
        if (!host || cup.rounds.length || this.state(code, to) !== "yes") return "no";
        if (this.cupOf(to)) return "playing";
        if (!cup.asked.includes(to)) cup.asked.push(to);
        this.keep(cup);
        return this.tell(to, code, "cup-ask", cup.id) ? "ok" : "away";
      }
      case "cup-join":
        if (seat) return "ok";
        if (!cup.asked.includes(code) || cup.rounds.length) return "gone";
        if (cup.seats.length >= cup.size) return "full";
        if (this.cupOf(code)) return "playing";
        cup.seats.push({ code, name: me.name });
        this.keep(cup);
        return "ok";
      case "cup-leave":
        if (!seat) return "ok";
        if (host || cup.rounds.length === 0) {
          if (host) { cup.over = true; this.keep(cup); return "ok"; }
          this.stir(cup, code);
          cup.seats = cup.seats.filter((one) => one.code !== code);
        } else {   // Whoever's left in their matches goes on
          for (const match of cup.rounds[cup.rounds.length - 1]) if (!match.won && (match.a === code || match.b === code)) match.won = match.a === code ? match.b : match.a;
          seat.code = "-" + code;
          this.settle(cup);
        }
        this.keep(cup);
        return "ok";
      case "cup-start": {
        if (!host || cup.rounds.length || cup.seats.length < 3) return "no";
        const codes = cup.seats.map((one) => one.code);
        for (let i = codes.length - 1; i > 0; i--) { const n = crypto.getRandomValues(new Uint32Array(1))[0] % (i + 1); [codes[i], codes[n]] = [codes[n], codes[i]]; }
        const size = codes.length > 4 ? 8 : 4;
        const spots = Array(size).fill(null);   // Everyone first gets a match of their own, so no match is empty
        codes.forEach((one, i) => { spots[i < size / 2 ? i * 2 : (i - size / 2) * 2 + 1] = one; });
        const round = [];
        for (let i = 0; i < size; i += 2) round.push({ a: spots[i], b: spots[i + 1], said: {} });
        cup.rounds = [round];
        this.settle(cup);
        this.keep(cup);
        return "ok";
      }
      case "cup-won": case "cup-pass": {
        const [r, n, who] = more;
        const match = (cup.rounds[Number(r)] || [])[Number(n)];
        if (!match || Number(r) !== cup.rounds.length - 1 || match.won) return "ok";
        if (who !== match.a && who !== match.b) return "no";
        if (what === "cup-pass") { if (!host) return "no"; match.won = who; }
        else {
          if (code !== match.a && code !== match.b) return "no";
          match.said[code] = who;
          match.said.at ||= Date.now();
        }
        this.settle(cup);
        this.keep(cup);
        return "ok";
      }
      default: return "what";
    }
  }

  //--- The Trainer Board

  board(code, what, rest, me) {
    const [id] = rest;
    switch (what) {
      case "board": {
        const [how, from] = rest;
        const order = how === "top" ? "plays DESC, at DESC" : "at DESC";
        const mine = how === "mine";
        const rows = this.sql.exec(`SELECT id, code, author, name, version, team, plays, wins FROM trainer WHERE ${mine ? "code = ?" : "(SELECT COUNT(*) FROM report WHERE report.id = trainer.id) < 3 AND code != ?"} ORDER BY ${order} LIMIT 31 OFFSET ?`, code, Math.max(0, Number(from) || 0)).toArray();
        return [line("more", rows.length > 30 ? 1 : 0), ...rows.slice(0, 30).map((one) => line("trainer", one.id, one.code === code ? 1 : 0, this.state(code, one.code) === "yes" ? 1 : 0, one.author, one.name, one.version, one.team, one.plays, one.wins))];
      }
      case "board-see": { const one = this.one("SELECT body FROM trainer WHERE id = ?", id); return one ? [line("body", one.body)] : "gone"; }
      case "board-post": {
        const [, name, version, team, body] = rest;
        if (!/^[0-9a-f]{16}$/.test(id) || !body || body.length > 20_000 || team.length > 300) return "no";
        if (RUDE.test(name.replace(/[^a-z]/gi, "")) || RUDE.test(me.name.replace(/[^a-z]/gi, ""))) return "rude";
        if (this.one("SELECT COUNT(*) AS n FROM trainer WHERE code = ?", code).n >= MOST_POSTED) return "full";
        this.sql.exec("INSERT OR IGNORE INTO trainer VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, 0)", id, code, me.name, clean(name, 15), clean(version, 20), clean(team, 300), body, Date.now());
        return "ok";
      }
      case "board-drop": this.sql.exec("DELETE FROM trainer WHERE id = ? AND code = ?", id, code); return "ok";
      case "board-score": this.sql.exec("UPDATE trainer SET plays = plays + 1, wins = wins + ? WHERE id = ? AND code != ?", rest[1] === "1" ? 1 : 0, id, code); return "ok";
      case "board-report": this.sql.exec("INSERT OR IGNORE INTO report VALUES (?, ?)", id, code); return "ok";
      default: return "what";
    }
  }

  //--- Battles being watched

  show(code, what, rest) {
    if (what === "show-open") {
      const [theirs, head] = rest;
      const show = { codes: [code, theirs].filter(Boolean), lines: [head], seers: new Set(), over: false };
      for (const one of show.codes) this.shows.set(one, show);
      return null;
    }
    const show = this.shows.get(what === "watch" || what === "watch-stop" ? rest[0] : code);
    if (what === "watch") {
      if (!show || !(this.state(code, rest[0]) === "yes" || this.rivals(code, rest[0]))) return "gone";
      show.seers.add(code);
      return show.lines.map((one) => line("show", one));
    }
    if (!show) return null;
    if (what === "watch-stop") show.seers.delete(code);
    else if (what === "show") {
      if (show.lines.length >= MOST_SHOWN) return null;
      show.lines.push(rest[0]);
      for (const one of show.seers) if (!this.tell(one, code, "show", rest[0])) show.seers.delete(one);
    } else if (what === "show-end") {
      for (const one of show.seers) this.tell(one, code, "show", "");
      for (const one of show.codes) if (this.shows.get(one) === show) this.shows.delete(one);
    }
    return null;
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
        if ((state !== "yes" && !this.rivals(code, to)) || !KINDS.has(kind)) return "no";
        const one = this.here.get(to);
        if (!one || Date.now() - one.heard > AWAY) return "away";
        return this.tell(to, code, kind, text || "") ? null : "full";
      }
      case "mail": {
        const [id, whose, kind, body] = rest;
        if (!/^[0-9a-f]{12,32}$/.test(id) || !body) return "no";
        if (this.one("SELECT 1 FROM done WHERE id = ?", id) || this.one("SELECT 1 FROM mail WHERE id = ?", id)) return "ok";   // It got here before
        if (this.state(code, whose) !== "yes") return "no";
        if (this.one("SELECT COUNT(*) AS n FROM mail WHERE whose = ?", whose).n >= MOST_MAIL) return "full";
        this.post(id, whose, code, me.name, clean(kind, 12), body);
        return "ok";
      }
      case "mail-got":
        for (const id of (to || "").split(",").slice(0, 60)) if (this.one("SELECT 1 FROM mail WHERE id = ? AND whose = ?", id, code)) { this.sql.exec("DELETE FROM mail WHERE id = ?", id); this.finish(id, "got"); }
        return "ok";
      case "wonder": {
        const [id, version, body] = rest;
        if (!/^[0-9a-f]{12,32}$/.test(id) || !body) return "no";
        const before = this.one("SELECT how FROM done WHERE id = ?", id);
        if (before) return before.how;
        if (this.one("SELECT 1 FROM wonder WHERE id = ?", id)) return "waiting";
        const other = this.one("SELECT * FROM wonder WHERE code != ? AND version = ? ORDER BY at LIMIT 1", code, version);
        if (!other) { this.sql.exec("INSERT INTO wonder VALUES (?, ?, ?, ?, ?, ?)", id, code, me.name, version, body, Date.now()); return "waiting"; }
        this.sql.exec("DELETE FROM wonder WHERE id = ?", other.id);
        this.finish(other.id, "traded");
        this.finish(id, "traded");
        this.post("a" + id.slice(1), code, other.code, other.name, "wonder", other.body);
        this.post("b" + other.id.slice(1), other.code, code, me.name, "wonder", body);
        return "traded";
      }
      case "wonder-back": {
        const id = to;
        const before = this.one("SELECT how FROM done WHERE id = ?", id);
        if (before) return before.how;
        if (this.one("SELECT 1 FROM wonder WHERE id = ? AND code = ?", id, code)) this.sql.exec("DELETE FROM wonder WHERE id = ?", id);
        this.finish(id, "back");
        return "back";
      }
      default:
        if (what.startsWith("cup-")) return this.cup(code, me, what, rest);
        if (what.startsWith("board")) return this.board(code, what, rest, me);
        if (what.startsWith("show") || what.startsWith("watch")) return this.show(code, what, rest);
        return "what";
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
