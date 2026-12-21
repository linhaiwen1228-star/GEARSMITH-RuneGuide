const fs = require("fs"),
  crypto = require("crypto");
function pack(file, resources) {
  let h = Buffer.alloc(112);
  h.write("GDPC");
  [3, 4, 6, 1, 2, 112].forEach((n, i) => h.writeUInt32LE(n, i * 4 + 4));
  let p = 112,
    data = [h],
    count = Buffer.alloc(4),
    index = [count];
  count.writeUInt32LE(Object.keys(resources).length);
  for (let [name, bytes] of Object.entries(resources)) {
    let v = Buffer.from(bytes),
      n = Buffer.byteLength(name),
      l = n + ((4 - (n % 4)) % 4),
      rec = Buffer.alloc(4 + l + 36);
    rec.writeUInt32LE(l);
    rec.write(name, 4);
    rec.writeUInt32LE(p - 112, 4 + l);
    rec.writeUInt32LE(v.length, 12 + l);
    crypto
      .createHash("md5")
      .update(v)
      .digest()
      .copy(rec, 20 + l);
    index.push(rec);
    let pad = (16 - (v.length % 16)) % 16;
    data.push(v, Buffer.alloc(pad));
    p += v.length + pad;
  }
  h.writeUInt32LE(p, 32);
  fs.writeFileSync(file, Buffer.concat([...data, ...index]));
}
module.exports = pack;
