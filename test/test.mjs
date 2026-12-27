// geek-launcher.ps1 のテスト。公式サイトには触れず、手元の偽サーバーで確かめる。
// 使い方: node test/test.mjs <手元の正規 geek.exe> <使い捨てフォルダ>
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync, spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const [realExe, tmp] = process.argv.slice(2);
const launcher = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'geek-launcher.ps1');
const root = path.join(tmp, 'run-' + Date.now());
const src = path.join(root, 'src');
fs.mkdirSync(src, { recursive: true });
const ps = (cmd) => execFileSync('powershell.exe', ['-NoProfile', '-Command', cmd], { encoding: 'utf8' });

// 古い版の代わり（1.0.0.0 の空の exe）と、配布 zip を用意する
fs.writeFileSync(path.join(src, 'old.cs'), '[assembly: System.Reflection.AssemblyFileVersion("1.0.0.0")] class P { static void Main() { System.Threading.Thread.Sleep(20000); } }');
execFileSync('C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe', ['/nologo', '/out:' + path.join(src, 'old.exe'), path.join(src, 'old.cs')]);
const real = fs.readFileSync(realExe);
const tampered = Buffer.from(real); tampered[Math.floor(real.length / 2)] ^= 0xff;
const payload = { good: real, tampered, othersigner: fs.readFileSync('C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'), unsigned: fs.readFileSync(path.join(src, 'old.exe')) };
for (const [name, data] of Object.entries(payload)) {
  fs.mkdirSync(path.join(src, name));
  fs.writeFileSync(path.join(src, name, 'geek.exe'), data);
}
ps(Object.keys(payload).map((n) => `Compress-Archive -LiteralPath '${path.join(src, n, 'geek.exe')}' -DestinationPath '${path.join(src, n + '.zip')}'`).join('; '));

const hits = {};
const server = http.createServer((req, res) => {
  const [, kase, file] = req.url.split('/');
  (hits[kase] ??= []).push(req.method);
  if (file === 'hang.zip') return;                       // 応答しない
  const p = path.join(src, file);
  if (!fs.existsSync(p)) { res.writeHead(404); return res.end(); }
  const body = fs.readFileSync(p);
  res.writeHead(200, { 'Content-Length': body.length, 'Last-Modified': 'Thu, 10 Dec 2026 15:31:22 GMT', ETag: `"${file}"` });
  res.end(req.method === 'HEAD' ? undefined : body);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const port = server.address().port;

const run = (base, url) => new Promise((resolve) => {
  const t = Date.now();
  let out = '';
  const p = spawn('powershell.exe', ['-NoProfile', '-Command', `[Console]::OutputEncoding=[Text.Encoding]::UTF8; & '${launcher}' -UpdateOnly -BaseDir '${base}' -Url '${url}'`]);
  p.stdout.on('data', (d) => (out += d)); p.stderr.on('data', (d) => (out += d));
  p.on('close', () => resolve({ out: out.trim(), sec: (Date.now() - t) / 1000 }));
});
const same = (a, b) => fs.existsSync(a) && fs.readFileSync(a).equals(b);
const old = payload.unsigned;

async function kase(name, { zip, start, url, before, times = 1, check }) {
  const base = path.join(root, name);
  const exe = path.join(base, 'app', 'geek.exe');
  fs.mkdirSync(path.dirname(exe), { recursive: true });
  if (start) fs.writeFileSync(exe, start);
  const cleanup = before?.(exe);
  let r;
  for (let i = 0; i < times; i++) r = await run(base, url ?? `http://127.0.0.1:${port}/${name}/${zip}`);
  cleanup?.();
  const ok = check({ exe, base, r, hits: hits[name] ?? [] });
  return { ケース: name, 結果: ok ? 'OK' : 'NG', 秒: r.sec.toFixed(1), 記録: r.out.replace(/\s+/g, ' ').slice(0, 150) };
}

const keptOld = ({ exe, r }) => same(exe, old) && r.out.includes('更新できませんでした');
const results = await Promise.all([
  kase('update', { zip: 'good.zip', start: old, check: ({ exe, base, r }) => same(exe, real) && same(path.join(base, 'old', 'geek-previous.exe'), old) && r.out.includes('更新しました') }),
  kase('first-install', { zip: 'good.zip', check: ({ exe }) => same(exe, real) }),
  kase('second-run', { zip: 'good.zip', start: real, times: 2, check: ({ exe, r, hits }) => same(exe, real) && r.out.includes('最新です') && hits.join() === 'HEAD,GET,HEAD' }),
  kase('tampered', { zip: 'tampered.zip', start: old, check: keptOld }),
  kase('othersigner', { zip: 'othersigner.zip', start: old, check: keptOld }),
  kase('unsigned', { zip: 'unsigned.zip', start: old, check: keptOld }),
  kase('offline', { url: 'http://127.0.0.1:9/geek.zip', start: old, check: keptOld }),
  kase('hang', { zip: 'hang.zip', start: old, check: ({ r, ...x }) => keptOld({ r, ...x }) && r.sec < 12 }),
  kase('running', { zip: 'good.zip', start: old, before: (exe) => { const p = spawn(exe); return () => p.kill(); }, check: ({ exe, r }) => same(exe, real) || (same(exe, old) && r.out.includes('更新できませんでした')) }),
]);
server.closeAllConnections(); server.close();
console.table(results);
process.exitCode = results.every((r) => r.結果 === 'OK') ? 0 : 1;
