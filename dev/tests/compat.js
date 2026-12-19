const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const errs = [];
  const dev = async () => { const p = await (await b.newContext()).newPage(); p.on('pageerror', e => errs.push(e.message)); return p; };
  const n = 'Compat' + Date.now() % 100000;
  // "future" device: same app, but writes data a newer version would add
  const f = await dev(); await f.goto((process.env.BASE || 'http://127.0.0.1:8088') + '/a.html'); await f.click('[data-act="lk-tab"][data-m="create"]');
  await f.fill('#cname', n); await f.fill('#pass', 'compat pass 1'); await f.fill('#pass2', 'compat pass 1'); await f.click('#createBtn'); await f.waitForSelector('.grid');
  await f.evaluate(async () => { S.data.futureFeature = { budgets: [1, 2, 3] }; S.data.habits[0].color = 'teal'; S.data.money = money(); S.data.money.newThing = 'kept'; S.data.appv = APP_VERSION + 1; await persist(); await cloudPush(); });
  // this version on another device
  const o = await dev(); await o.goto((process.env.BASE || 'http://127.0.0.1:8088') + '/a.html'); await o.fill('#lname', n); await o.fill('#pass', 'compat pass 1'); await o.click('#loginBtn'); await o.waitForSelector('.grid');
  console.log('update banner shown:', !!(await o.$('.update-bar')));
  await o.evaluate(async () => { toggleCheck(S.data.habits[1].id, todayKey()); changed(); await new Promise(r => setTimeout(r, 400)); await cloudPush(); });
  await f.evaluate(() => cloudPull(false)); await f.waitForTimeout(500);
  console.log('after older version saved, newer data kept:', JSON.stringify(await f.evaluate(() => ({ ff: S.data.futureFeature, color: S.data.habits[0].color, mn: S.data.money.newThing, edit: checked(S.data.habits[1].id, todayKey()) }))));
  console.log('errors', errs); await b.close();
})();
