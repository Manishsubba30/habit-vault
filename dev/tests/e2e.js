const { chromium } = require('playwright'); const fs = require('fs'); const { execSync } = require('child_process');
const BASE = process.env.BASE || 'http://127.0.0.1:8088', URL0 = BASE + '/a.html', LOCAL = BASE + '/local.html', OUT = __dirname + '/out/';
require('fs').mkdirSync(OUT, { recursive: true });
const psql = q => execSync(`su postgres -c "psql -At -d hvtest -c \\"${q}\\""`).toString().trim();
const log = (...a) => console.log(...a);
(async () => {
  psql('delete from public.hv_vaults');
  const b = await chromium.launch(); const errs = [];
  const dev = async (name, vp = { width: 1280, height: 860 }) => { const c = await b.newContext({ viewport: vp }); const p = await c.newPage(); p.on('pageerror', e => errs.push(name + ': ' + e.message)); p.on('console', m => m.type() === 'error' && !/Failed to load resource/.test(m.text()) && errs.push(name + ' console: ' + m.text())); return p; };
  const login = async (p, n, pw) => { await p.goto(URL0); await p.fill('#lname', n); await p.fill('#pass', pw); await p.click('#loginBtn'); };
  const syncText = p => p.$eval('.side [data-sync]', e => e.hidden ? '(hidden)' : e.textContent);
  const waitSynced = async p => { await p.waitForTimeout(1700); for (let i = 0; i < 40; i++){ const t = await syncText(p).catch(() => ''); if (t === 'Synced') return t; await p.waitForTimeout(250); } return syncText(p); };

  // A. device 1 creates
  const d1 = await dev('d1'); await d1.goto(URL0);
  await d1.click('[data-act="lk-tab"][data-m="create"]'); await d1.fill('#cname', 'Manish'); await d1.fill('#pass', 'correct horse'); await d1.fill('#pass2', 'correct horse'); await d1.click('#createBtn'); await d1.waitForSelector('.grid');
  log('A create -> sync:', await waitSynced(d1));
  await d1.evaluate(() => { const H = S.data.habits; for (let d = new Date(2026, 11, 1); dkey(d) < todayKey(); d = addDays(d, 1)) H.forEach((h, i) => { if ((i + d.getDate()) % 3) toggleCheck(h.id, dkey(d)); }); changed(); });
  await d1.click('.nav-i[data-v="trackers"]'); await d1.click('[data-act="tr-tab"][data-t="gym"]'); await d1.waitForSelector('.gy'); await d1.setInputFiles('#gy-photo-in', __dirname + '/body.jpg'); await d1.waitForSelector('.gy-gal img[src]');
  log('A edits+photo -> sync:', await waitSynced(d1), '| db:', psql("select count(*)||' vault, rev '||max(rev) from public.hv_vaults"), '|', psql('select count(*) from public.hv_photos'), 'photo');
  const row = psql('select id, length(data) from public.hv_vaults'); const dataDump = psql('select data from public.hv_vaults') + psql('select data from public.hv_photos');
  log('K at rest: id', row, '| plaintext in DB?', /Manish|Gym|Wake up|correct horse/.test(dataDump));

  // B. device 2 logs in fresh
  const d2 = await dev('d2', { width: 390, height: 844 }); await login(d2, 'manish', 'correct horse'); await d2.waitForSelector('.grid', { timeout: 20000 });
  const c1 = await d1.evaluate(() => JSON.stringify(S.data.checks)), c2 = await d2.evaluate(() => JSON.stringify(S.data.checks));
  log('B other device: same checks?', c1 === c2, '| gym photos meta:', await d2.evaluate(() => S.data.gym.photos.length));
  await d2.click('.nav-i[data-v="trackers"]'); await d2.click('[data-act="tr-tab"][data-t="gym"]'); await d2.waitForSelector('.gy-gal img[src]', { timeout: 15000 });
  log('B photo downloaded+decrypted on device 2: yes');
  await d2.screenshot({ path: OUT + 'd2-phone.png' });

  // C. device 2 edits, device 1 pulls
  const hid = await d2.evaluate(() => S.data.habits[0].id), tk = await d2.evaluate(() => todayKey());
  await d2.evaluate(([h, k]) => { toggleCheck(h, k); changed(); }, [hid, tk]); log('C d2 edit -> sync:', await waitSynced(d2));
  await d1.click('.nav-i[data-v="settings"]'); await d1.click('[data-act="sync-now"]'); await d1.waitForTimeout(800);
  log('C d1 pulled d2 change:', await d1.evaluate(([h, k]) => checked(h, k), [hid, tk]), '| flash:', await d1.textContent('#flash').catch(() => '-'));

  // D. conflict: d2 is stale, both edit
  await d1.evaluate(() => { S.data.tasks[todayKey()] = [{ id: uid(), text: 'from d1', done: false }]; changed(); }); await waitSynced(d1);
  await d2.evaluate(() => { S.data.tasks[todayKey()] = [{ id: uid(), text: 'from d2', done: false }]; changed(); }); await d2.waitForTimeout(3000);
  log('D conflict: d2 now shows', await d2.evaluate(() => (S.data.tasks[todayKey()] || []).map(t => t.text).join(',')), '| flash:', (await d2.textContent('#flash').catch(() => '-')).slice(0, 60));

  // E/F. taken name, wrong passcode
  const d3 = await dev('d3'); await d3.goto(URL0); await d3.click('[data-act="lk-tab"][data-m="create"]'); await d3.fill('#cname', 'MANISH'); await d3.fill('#pass', 'other pass 1'); await d3.fill('#pass2', 'other pass 1'); await d3.click('#createBtn'); await d3.waitForTimeout(800);
  log('E taken:', await d3.textContent('#lockMsg'));
  await d3.click('[data-act="lk-tab"][data-m="login"]'); await d3.fill('#lname', 'Manish'); await d3.fill('#pass', 'wrong pass'); await d3.click('#loginBtn'); await d3.waitForTimeout(2500);
  log('F wrong pass:', await d3.textContent('#lockMsg'));

  // G. change passcode on d1 -> d2 notices; d2 re-login with new pass works incl. photo
  await d1.click('.nav-i[data-v="settings"]'); await d1.fill('#cp-old', 'correct horse'); await d1.fill('#cp-new', 'brand new pass'); await d1.fill('#cp-new2', 'brand new pass'); await d1.click('form[data-form="changePass"] button'); await d1.waitForTimeout(4000);
  log('G change pass:', await d1.textContent('#cp-msg'), '| sync:', await waitSynced(d1));
  await d2.evaluate(() => cloudPull(false)); await d2.waitForTimeout(800); log('G d2 pill:', await d2.$eval('[data-sync]', e => e.textContent));
  await d2.evaluate(() => lock()); await d2.waitForSelector('#loginForm'); await d2.fill('#lname', 'Manish'); await d2.fill('#pass', 'correct horse'); await d2.click('#loginBtn'); await d2.waitForTimeout(4000);
  log('G old pass on d2 now:', await d2.textContent('#lockMsg'));
  const d4 = await dev('d4'); await login(d4, 'Manish', 'brand new pass'); await d4.waitForSelector('.grid', { timeout: 20000 });
  await d4.click('.nav-i[data-v="trackers"]'); await d4.click('[data-act="tr-tab"][data-t="gym"]'); await d4.waitForSelector('.gy-gal img[src]', { timeout: 15000 }); log('G new pass on fresh device: ok, photo ok');

  // H. older device-only vault (same site) moves online on first login
  const d5 = await dev('d5'); await d5.goto(LOCAL); await d5.click('[data-act="lk-tab"][data-m="create"]'); await d5.fill('#cname', 'Asha'); await d5.fill('#pass', 'asha secret'); await d5.fill('#pass2', 'asha secret'); await d5.click('#createBtn'); await d5.waitForSelector('.grid');
  await d5.evaluate(async () => { S.data.habits[0].name = 'Asha habit'; changed(); await flush(); }); await d5.goto(URL0); await d5.fill('#lname', 'Asha'); await d5.fill('#pass', 'asha secret'); await d5.click('#loginBtn'); await d5.waitForSelector('.grid');
  log('H adopt:', await waitSynced(d5)); const d6 = await dev('d6'); await login(d6, 'asha', 'asha secret'); await d6.waitForSelector('.grid', { timeout: 20000 }); log('H on another device:', await d6.evaluate(() => S.data.habits[0].name));

  // I. server down then back
  fs.writeFileSync('/tmp/shim-down', '1'); await d6.evaluate(() => { toggleCheck(S.data.habits[1].id, todayKey()); changed(); }); await d6.waitForTimeout(3500);
  log('I down pill:', await d6.$eval('.side [data-sync]', e => e.textContent)); fs.unlinkSync('/tmp/shim-down');
  await d6.click('.nav-i[data-v="settings"]'); await d6.click('[data-act="sync-now"]'); log('I back:', await waitSynced(d6));
  await d6.screenshot({ path: OUT + 'settings-sync.png', fullPage: true });

  // J. erase online
  await d6.fill('#erase-conf', 'ERASE'); await d6.click('[data-act="erase"]'); await d6.waitForSelector('#loginForm'); await login(d6, 'asha', 'asha secret'); await d6.waitForTimeout(2500);
  log('J after erase:', await d6.textContent('#lockMsg'), '| db vaults:', psql('select count(*) from public.hv_vaults'));

  await d3.goto(URL0); await d3.screenshot({ path: OUT + 'lock-cloud.png' });
  log('errors:', errs); await b.close();
})();
