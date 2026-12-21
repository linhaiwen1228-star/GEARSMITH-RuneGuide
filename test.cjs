const fs = require("node:fs"),
  path = require("node:path"),
  assert = require("node:assert/strict");
const { reconcile, verify, hash, version } = require("./install.cjs");
const [input, signed] = process.argv.slice(2);
const raw = fs.readFileSync(signed);
const p = verify(raw);
const temp = fs.mkdtempSync(
  path.join(path.dirname(path.resolve(signed)), "verify-"),
);
const file = path.join(temp, "GEARSMITH.pck");
const bad = JSON.parse(raw);
bad.data = Buffer.from("bad payload").toString("base64");
assert.throws(() => verify(JSON.stringify(bad)), /签名/);
assert(version("1.10.0") > version("1.9.9"));
fs.writeFileSync(file, "unrecognized build");
assert.throws(() => reconcile(temp, raw, null, false, () => false), /不匹配/);
assert.equal(fs.readFileSync(file, "utf8"), "unrecognized build");
fs.copyFileSync(input, file);
assert.throws(() => reconcile(temp, raw, null, false, () => true), /正在运行/);
assert.throws(
  () => reconcile(temp, raw, { version: "99.0.0" }, false, () => false),
  /降级/,
);
console.log(reconcile(temp, raw, null, false, () => false));
assert.equal(hash(fs.readFileSync(file)), p.result);
console.log(reconcile(temp, raw, p, false, () => false));
console.log(reconcile(temp, raw, p, true, () => false));
assert.equal(hash(fs.readFileSync(file)), p.original);
console.log(
  "PASS signature, version, unknown input, busy, downgrade, install, repeat, restore",
);

