"use strict";
const fs = require("node:fs"),
  path = require("node:path"),
  crypto = require("node:crypto"),
  cp = require("node:child_process"),
  os = require("node:os");
const { hash, apply } = require("./engine.cjs");
const exe = (n) =>
  path.join(process.env.SystemRoot || "C:\\Windows", "System32", n + ".exe");
const run = (name, args) =>
  cp.execFileSync(exe(name), args, {
    windowsHide: true,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
const src = (n) => path.join(__dirname, n);

const read = (f) => fs.readFileSync(f);
function requireOk(x, msg) {
  if (!x) throw Error(msg);
}
function version(s) {
  requireOk(/^\d{1,5}\.\d{1,5}\.\d{1,5}$/.test(s), "错误的版本号");
  return BigInt(
    s
      .split(".")
      .map((x) => x.padStart(5, "0"))
      .join(""),
  );
}
function verify(raw) {
  const env = JSON.parse(raw);
  const data = Buffer.from(env.data, "base64");
  requireOk(
    crypto.verify(
      null,
      data,
      read(src("public.pem")),
      Buffer.from(env.signature, "base64"),
    ),
    "补丁签名无效，未应用",
  );
  const p = JSON.parse(data);
  requireOk(
    p.format === 1 &&
      /^[0-9a-f]{64}$/.test(p.original) &&
      /^[0-9a-f]{64}$/.test(p.result) &&
      /^\d+$/.test(p.build),
    "补丁格式不匹配",
  );
  version(p.version);
  return p;
}
function locate(manual) {
  if (manual) return path.resolve(manual);
  let roots = ["D:\\Program Files\\Steam", "C:\\Program Files (x86)\\Steam"];
  try {
    const p = run("reg", [
      "query",
      "HKCU\\Software\\Valve\\Steam",
      "/v",
      "SteamPath",
    ])
      .match(/REG_SZ\s+(.+)/)[1]
      .trim();
    roots.unshift(p);
    const v = fs.readFileSync(
      path.join(p, "steamapps", "libraryfolders.vdf"),
      "utf8",
    );
    for (let m of v.matchAll(/"path"\s+"([^"]+)"/g))
      roots.push(m[1].replaceAll("\\\\", "\\"));
  } catch {}
  for (let r of roots) {
    let d = path.join(r, "steamapps", "common", "GEARSMITH");
    if (fs.existsSync(path.join(d, "GEARSMITH.exe"))) return d;
  }
  throw Error("没有找到游戏，可将 GEARSMITH 安装文件夹拖到安装脚本上。");
}
function busy(dir) {
  const acf = path.resolve(dir, "../../appmanifest_5467120.acf");
  if (fs.existsSync(acf)) {
    let state = fs.readFileSync(acf, "utf8").match(/"StateFlags"\s+"(\d+)"/);
    if (!state || state[1] !== "4") return true;
  }
  return /"gearsmith\.exe"/i.test(
    run("tasklist", ["/FI", "IMAGENAME eq GEARSMITH.exe", "/FO", "CSV", "/NH"]),
  );
}
const fileHash = (file) => hash(read(file));
function replaceChecked(file, bytes, expected, current, guard) {
  let temp = file + "." + crypto.randomUUID() + ".stage";
  fs.writeFileSync(temp, bytes, { flag: "wx" });
  requireOk(
    fileHash(temp) === expected && fileHash(file) === current && !guard(),
    "资源包已变更或游戏正在运行，本次没有替换",
  );
  fs.renameSync(temp, file);
  requireOk(fileHash(file) === expected, "安装后校验异常，请从备份恢复");
}
// Only an exact match to a signed source or a previously verified target can be modified.
function reconcile(
  dir,
  raw,
  previous,
  restore = false,
  guard = () => busy(dir),
) {
  const p = verify(raw),
    f = path.join(dir, "GEARSMITH.pck");
  const backup = (meta) =>
    path.join(dir, "GEARSMITH.original." + meta.build + ".bak");
  requireOk(
    !guard(),
    "游戏正在运行或 Steam 正在更新，请退出游戏或等待下次检查",
  );
  const current = fileHash(f);
  if (restore) {
    let active = [previous, p].find((m) => m && m.result === current);
    if (!active) return "当前不是已知的 MOD 包，保留现有资源。";
    requireOk(fileHash(backup(active)) === active.original, "原版备份校验失败");
    replaceChecked(f, read(backup(active)), active.original, current, guard);
    return "已还原游戏原版，保留存档和备份。";
  }
  if (previous)
    requireOk(version(p.version) >= version(previous.version), "拒绝降级");
  if (current === p.result) {
    requireOk(
      fs.existsSync(backup(p)) && fileHash(backup(p)) === p.original,
      "未找到匹配的原版备份，未更改文件",
    );
    return "已是兼容版本 " + p.version + "，无需更改";
  }
  const old =
    previous && current === previous.result && previous.original === p.original;
  requireOk(
    current === p.original || old,
    "游戏包与当前补丁不匹配，保留原文件。等待发布适配版本。",
  );
  const bytes = read(old ? backup(previous) : f);
  requireOk(hash(bytes) === p.original, "原始文件校验失败");
  if (!fs.existsSync(backup(p)))
    fs.writeFileSync(backup(p), bytes, { flag: "wx" });
  requireOk(fileHash(backup(p)) === p.original, "原版备份校验失败");
  const staged = path.join(dir, "RuneGuide-" + crypto.randomUUID() + ".stage");
  apply(bytes, p, staged);
  requireOk(
    fileHash(staged) === p.result && fileHash(f) === current && !guard(),
    "安装校验失败或游戏已启动，保留原包",
  );
  fs.renameSync(staged, f);
  requireOk(fileHash(f) === p.result, "最终校验失败");
  return "已安装并验证符文向导 " + p.version + "，现在可从 Steam 启动。";
}
module.exports = { reconcile, verify, version, hash };
if (require.main === module) {
  try {
    const [action, dir] = process.argv.slice(2);
    requireOk(action === "install" || action === "restore", "请选择安装或卸载");
    const previous = {
      version: "1.0.0",
      build: "27561033",
      result:
        "2f2eccb90708b117c15c0affb1762298dd0cfbd38e567c440d226622d393fff0",
      original:
        "c53fecceacf989ca7f4df360398ee92e5bed39ccbfe614aab43a0a56e781d20a",
    };
    const folder = locate(dir);
    const prior =
      "33809accd542618a87477037201b413f8a2093bccfe422f56435abd021179ff4";
    const installed = fileHash(path.join(folder, "GEARSMITH.pck"));
    if (
      installed ===
      "e4715aca98d2a2317e08c172ff3dbeb0ce641a04e47f66eb4055fbbea79f728b"
    ) {
      previous.version = "1.2.1";
      previous.result = installed;
    } else if (installed === prior) {
      previous.version = "1.2.0";
      previous.result = prior;
    }
    console.log(
      reconcile(
        folder,
        read(src("guide.signed.json")),
        previous,
        action === "restore",
      ),
    );
  } catch (e) {
    console.error(e.message);
    process.exitCode = 1;
  }
}
