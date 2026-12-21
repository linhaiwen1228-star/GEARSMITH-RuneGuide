const fs = require("node:fs"),
  zlib = require("node:zlib"),
  crypto = require("node:crypto"),
  pack = require("./pack.cjs");
function hash(bytes) {
  return crypto.createHash("sha256").update(bytes).digest("hex");
}
function openPack(b) {
  let p = b.readUInt32LE(32),
    r = () => {
      let v = b.readUInt32LE(p);
      p += 4;
      return v;
    },
    n = r(),
    files = {};
  for (let i = 0; i < n; i++) {
    let l = r(),
      name = b.toString("utf8", p, p + l).replaceAll("\0", "");
    p += l;
    let off = r() + 112;
    p += 4;
    let size = r();
    p += 24;
    files[name] = b.subarray(off, off + size);
  }
  let dec = (k) => require("zlib").zstdDecompressSync(files[k].subarray(12));
  return { files, dec };
}
function u(v) {
  let b = Buffer.alloc(4);
  b.writeUInt32LE(v);
  return b;
}
// Replay edits over the local game's token stream. Preserve source maps and untouched bytes.
function apply(original, payload, output) {
  if (payload.format !== 1 || hash(original) !== payload.original)
    throw Error("Game build mismatch");
  let { files, dec } = openPack(original);
  for (let [k, op] of Object.entries(payload.patches)) {
    let f = "scripts/" + k + ".gdc";
    if (!Object.hasOwn(files, f)) throw Error("Unknown game script");
    let y = dec(f),
      { ip, cp, tp, ids, vals, newIds, newVals, edits } = op;
    let lines = y.readUInt32LE(8),
      count = y.readUInt32LE(12);
    let map = Buffer.from(y.subarray(cp, tp)),
      idx = new Uint32Array(count + 1);
    let q = tp,
      outputTokens = [],
      total = 0,
      edit = 0;
    for (let i = 0; i < count; ) {
      let current = edits[edit];
      if (current && current.start === i) {
        let ln = y.readUInt32LE(q + (y[q] & 128 ? 4 : 1));
        for (let j = 0; j < current.count; j++) {
          idx[i++] = total + current.columns[j];
          q += y[q] & 128 ? 8 : 5;
        }
        for (let [t, index] of current.code) {
          outputTokens.push(
            t === 1 || t === 2 || t === 3
              ? u(t + 128 + index * 256)
              : Buffer.from([t]),
            u(ln),
          );
          total++;
        }
        edit++;
      } else {
        idx[i++] = total++;
        let next = q + (y[q] & 128 ? 8 : 5);
        let t = y[q] & 127;
        outputTokens.push(
          t >= 1 && t <= 3
            ? y.subarray(q, next)
            : Buffer.concat([Buffer.from([t]), y.subarray(next - 4, next)]),
        );
        q = next;
      }
    }
    if (edit !== edits.length) throw Error("Missing edit");
    idx[count] = total;
    for (let j = 0; j < lines * 2; j++) {
      let p = map.readUInt32LE(j * 8);
      map.writeUInt32LE(idx[p] ?? total, j * 8);
    }
    let result = Buffer.concat([
      u(ids),
      u(vals),
      u(lines),
      u(total),
      y.subarray(16, ip),
      Buffer.from(newIds, "base64"),
      y.subarray(ip, cp),
      Buffer.from(newVals, "base64"),
      map,
      ...outputTokens,
    ]);
    files[f] = Buffer.concat([
      files[f].subarray(0, 8),
      u(result.length),
      zlib.zstdCompressSync(result),
    ]);
  }
  files["guide/bridge.gd"] = Buffer.from(payload.bridge);
  files["guide/panel.gd"] = Buffer.from(payload.panel);
  files["guide/catalog.json"] = Buffer.from(
    JSON.stringify(JSON.parse(files["site/wiki-data/zh.json"])),
  );
  pack(output, files);
}
module.exports = { openPack, apply, hash };
