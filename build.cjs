// Build-specific hooks. Only added tokens and offsets are exported, never game files.
const fs = require("node:fs"),
  path = require("node:path");
const { openPack, apply, hash } = require("./engine.cjs");
const version = process.argv[3] || "1.0.0";
if (!process.argv[2])
  throw Error("Usage: node build.cjs original.pck 1.0.0 output-directory");
const original = fs.readFileSync(process.argv[2]);
if (
  hash(original) !==
  "c53fecceacf989ca7f4df360398ee92e5bed39ccbfe614aab43a0a56e781d20a"
)
  throw Error("Unsupported input. Use the original Steam build 27561033.");
const { files, dec } = openPack(original);
const outdir = process.argv[4] || "dist";
fs.mkdirSync(outdir, { recursive: true });
let payload = {
  format: 1,
  version,
  build: "27561033",
  original: hash(original),
  patches: {},
  bridge: fs.readFileSync(path.join(__dirname, "bridge.gd"), "utf8"),
  panel: fs.readFileSync(path.join(__dirname, "panel.gd"), "utf8"),
};
function toks(k) {
  let y = dec("scripts/" + k + ".gdc"),
    q = 16,
    ids = [];
  for (let i = 0; i < y.readUInt32LE(0); i++) {
    let len = y.readUInt32LE(q);
    q += 4;
    let s = "";
    for (let j = 0; j < len; j++, q += 4)
      s += String.fromCodePoint((y.readUInt32LE(q) ^ 0xb6b6b6b6) >>> 0);
    ids.push(s);
  }
  let ip = q,
    vals = [];
  for (let i = 0; i < y.readUInt32LE(4); i++) {
    let n = y.readUInt32LE(q),
      t = n & 255;
    q += 4;
    if ([4, 21].includes(t)) {
      let l = y.readUInt32LE(q);
      q += 4;
      vals.push(y.toString("utf8", q, q + l));
      q += Math.ceil(l / 4) * 4;
    } else if ([1, 2, 3].includes(t)) {
      let len = n & 65536 ? 8 : 4;
      vals.push(
        t === 3
          ? len === 8
            ? y.readDoubleLE(q)
            : y.readFloatLE(q)
          : y.readInt32LE(q),
      );
      q += len;
    } else if (t === 0) vals.push("nil");
    else throw Error(t);
  }
  let cp = q;
  q += 16 * y.readUInt32LE(8);
  let tp = q,
    lines = {},
    arr = [];
  for (let i = 0; i < y.readUInt32LE(12); i++) {
    let a = y.readUInt32LE(q);
    q += a & 128 ? 4 : 1;
    let l = y.readUInt32LE(q);
    q += 4;
    let t = a & 127,
      index = a >>> 8;
    arr.push({
      t,
      index: t === 1 || t === 2 || t === 3 ? index : 0,
      l,
      v: t === 2 ? ids[index] : t === 3 ? vals[index] : "@" + t,
    });
  }
  return { ip, cp, tp, y, arr, ids, vals };
}
function u(n) {
  let v = Buffer.alloc(4);
  v.writeUInt32LE(n >>> 0);
  return v;
}
function patch(k, ops) {
  let { ip, cp, tp, y, arr, ids, vals } = toks(k),
    newIds = [],
    newVals = [],
    edits = [];
  function token(v) {
    if (typeof v === "number") return { t: v, index: 0 };
    let j = ids.indexOf(v);
    if (j < 0) {
      j = ids.push(v) - 1;
      newIds.push(
        u(v.length),
        ...[...v].map((c) => u(c.charCodeAt(0) ^ 0xb6b6b6b6)),
      );
    }
    return { t: 2, index: j };
  }
  let s = "res://guide/bridge.gd",
    si = vals.push(s) - 1;
  newVals.push(
    u(4),
    u(s.length),
    Buffer.from(s),
    Buffer.alloc((4 - (s.length % 4)) % 4),
  );
  let call = (method, ...args) => [
    64,
    77,
    { t: 3, index: si },
    78,
    81,
    method,
    77,
    ...args.flatMap((a, i) => (i ? [79, a] : [a])).flat(Infinity),
    78,
  ];

  for (let i = 0; i < arr.length; ) {
    let start = i,
      l = arr[i].l;
    while (i < arr.length && arr[i].l === l) i++;
    if (!ops[l]) continue;
    let a = arr.slice(start, i),
      v = ops[l](a, call);
    delete ops[l];
    let code = v
      .flat(Infinity)
      .map((e) => (typeof e === "object" ? e : token(e)));
    edits.push({
      start,
      count: a.length,
      columns: a.map((x) => Math.max(0, v.indexOf(x))),
      code: code.map((e) => [e.t, e.index]),
    });
  }
  if (Object.keys(ops).length)
    throw Error("Expected game line not found in " + k);
  payload.patches[k] = {
    ip,
    cp,
    tp,
    ids: ids.length,
    vals: vals.length,
    newIds: Buffer.concat(newIds).toString("base64"),
    newVals: Buffer.concat(newVals).toString("base64"),
    edits,
  };
}
function wrap(name, method, ...args) {
  return (a, c) => a.map((x) => (x.v === name ? c(method, x, ...args) : x));
}
const regular = (a, c) => [a[0], ...c("normal_size"), 10, ...a.slice(1)];
const small = (a, c) => [...a.slice(0, 4), ...c("rect", a.slice(4))];
patch("core/boot_window", {
  169: (a, c) => [...a.slice(0, 4), ...c("screen_size", a.slice(4))],
  175: regular,
  182: small,
});
// The native console listener also receives the guide shortcut.
patch("ui/dev/dev_console", {
  169: (a, c) => [...a.slice(0, -1), 11, ...c("ok"), a.at(-1)],
});
patch("ui/game_ui", {
  700: regular,
  801: regular,
  2074: small,
  579: (a, c) => [a[0], ...c("attach", 65), 10, ...a.slice(1)],
  4780: (a, c) => [a[0], a[1], 11, ...c("key_input", 65, "event"), 84],
});
patch("core/game_state", {
  2649: wrap("amount", "embers"),
  2650: wrap("amount", "embers"),
  2652: wrap("amount", "embers"),
  737: (a, c) => [...a.slice(0, 2), ...c("start", 65, a[2])],
  1953: (a, c) => [a[0], ...c("pick", a.slice(1), 65, "keys")],
});
patch("core/game_state_gems", { 67: wrap("gem", "found", "state", "found") });
patch("core/game_state_forge", {
  438: (a, c) => [
    ...a.slice(0, 4),
    ...c("options", a.slice(4), "state", "pool", "exclude"),
  ],
  645: (a, c) => [
    ...a.slice(0, 6),
    ...c("got", a.slice(6, 12), "state"),
    ...a.slice(12),
  ],
});
patch("data/rune_slots", {
  229: wrap("out", "deal", "state", ["ctx", 81, "whole"]),
  266: wrap("key", "pick", "state", ["ctx", 81, "whole"]),
  278: wrap("key", "pick", "state", ["ctx", 81, "whole"]),
});
patch("spire/spire_vault", {
  1681: (a, c) => [...a.slice(0, 4), ...c("restore_wing", a.slice(4), "raw")],
});
patch("spire/spire_forge_ui", {
  383: wrap("panel", "station"),
  2815: (a, c) => [a[0], ...c("editing", 65), 11, ...a.slice(1)],
});
const prefer = (a, c) => [
  ...a.slice(0, 8),
  ...c(
    "effects",
    a.slice(8, -3),
    "slot",
    a[1].v === "line" ? "kept" : "others",
  ),
  ...a.slice(-3),
];
patch("spire/spire_gear", {
  136: (a, c) => [a[0], ...c("crafted", a.slice(1), "slot")],
  213: prefer,
  644: prefer,
  133: wrap("grade", "grade", "base", "steps"),
});
patch("spire/spire_sets", {
  210: (a, c) => [...a.slice(0, 4), ...c("wing", a.slice(4))],
});
patch("spire/spire_runes", {
  101: (a, c) => [...a.slice(0, 4), ...c("quality", a.slice(4))],
  102: (a, c) => [...a.slice(0, 4), ...c("rune", a.slice(4))],
});
const plus = (a, c) => [...a.slice(0, -1), ...c("material", a.at(-1), "id")];
patch("spire/spire_loot", {
  345: (a, c) => [...a.slice(0, 4), ...c("tower", a.slice(4), "trial")],
  358: wrap("entry", "banked", "melted"),
  387: plus,
  413: plus,
  431: plus,
  462: wrap("count", "shards"),
  463: wrap("count", "shards"),
  464: wrap("count", "shards"),
  705: wrap("n", "shards"),
  707: wrap("n", "shards"),
  708: wrap("n", "shards"),
});
patch("spire/spire_checkpoint", {
  228: (a, c) => [...a.slice(0, 4), ...c("shards", a.slice(4))],
});
patch("spire/spire_shards", {
  65: wrap("count", "shards"),
  66: wrap("count", "shards"),
  67: wrap("count", "shards"),
  68: wrap("count", "shards"),
});

const output = path.join(outdir, "RuneGuide.pck");
apply(original, payload, output);
payload.result = hash(fs.readFileSync(output));
const data = JSON.stringify(payload);
fs.writeFileSync(path.join(outdir, "guide.json"), data);
console.log(
  "Built",
  version,
  payload.result,
  Object.keys(payload.patches).length,
  "scripts",
);
