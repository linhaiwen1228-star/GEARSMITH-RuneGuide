const fs = require("node:fs"),
  path = require("node:path"),
  crypto = require("node:crypto");
const key = crypto.createPrivateKey({
  key: Buffer.from(fs.readFileSync(0, "utf8").trim(), "base64"),
  format: "der",
  type: "pkcs8",
});
const data = fs.readFileSync(process.argv[2]);
const signature = crypto.sign(null, data, key);
if (
  !crypto.verify(
    null,
    data,
    fs.readFileSync(path.join(__dirname, "public.pem")),
    signature,
  )
)
  throw Error("Key mismatch");
fs.writeFileSync(
  path.join(path.dirname(process.argv[2]), "guide.signed.json"),
  JSON.stringify({
    data: data.toString("base64"),
    signature: signature.toString("base64"),
  }),
);
