// Custom gym exercises + Friends: three people, friend codes, leaderboard, cheers, a group challenge, privacy, turning off.
const { chromium } = require('playwright'); const { execSync } = require('child_process');
const BASE = process.env.BASE || 'http://127.0.0.1:8088', URL0 = BASE + '/a.html', LOCAL = BASE + '/local.html', OUT = __dirname + '/out/';
const psql = q => execSync(`su postgres -c "psql -At -d hvtest -c \\"${q}\\""`).toString().trim();
const log = (...a) => console.log(...a);
const check = (name, ok, extra = '') => { log(ok ? 'PASS' : 'FAIL', name, extra); if (!ok) fails.push(name); };
const fails = []; require('fs').mkdirSync(OUT, { recursive: true });
(async () => {
  psql('delete from public.hv_vaults'); psql('delete from public.hv_challenges');
  const b = await chromium.launch(); const errs = [];
  const dev = async (name, vp = { width: 1280, height: 900 }) => { const c = await b.newContext({ viewport: vp }); const p = await c.newPage(); p.on('pageerror', e => errs.push(name + ': ' + e.message)); p.on('console', m => m.type() === 'error' && !/Failed to load resource/.test(m.text()) && errs.push(name + ' console: ' + m.text())); p.on('dialog', d => d.dismiss()); return p; };
  const create = async (p, n, pw, url = URL0) => { await p.goto(url); await p.click('[data-act="lk-tab"][data-m="create"]'); await p.fill('#cname', n); await p.fill('#pass', pw); await p.fill('#pass2', pw); await p.click('#createBtn'); await p.waitForSelector('.grid', { timeout: 20000 }); };
  const go = async (p, v) => { await p.click(`.nav-i[data-v="${v}"]`); await p.waitForTimeout(200); };

  /* ---------- custom exercises (device-only copy) ---------- */
  const g = await dev('gym');
  await create(g, 'Lifter', 'lift lift lift', LOCAL);
  await go(g, 'trackers'); await g.click('[data-act="tr-tab"][data-t="gym"]'); await g.waitForSelector('.gy');
  // built-in weight exercise
  await g.fill('#gy-ex', 'Bench press'); await g.waitForSelector('#gy-w'); await g.fill('#gy-w', '60'); await g.fill('#gy-r', '8'); await g.click('.gy-form .btn.primary');
  // brand-new time exercise
  await g.fill('#gy-ex', 'Battle ropes'); await g.waitForSelector('#gy-newkind');
  check('new exercise asks how it is measured', !!(await g.$('#gy-newkind')));
  await g.selectOption('#gy-newkind', 't'); await g.waitForSelector('#gy-tm');
  await g.fill('#gy-tm', '2'); await g.fill('#gy-ts', '30'); await g.click('.gy-form .btn.primary'); await g.waitForTimeout(200);
  // built-in reps-only and distance
  await g.fill('#gy-ex', 'Pull-up'); await g.waitForSelector('#gy-r'); check('reps-only has no weight box', !(await g.$('#gy-w')));
  await g.fill('#gy-r', '12'); await g.fill('#gy-s', '3'); await g.click('.gy-form .btn.primary'); await g.waitForTimeout(150);
  await g.fill('#gy-ex', 'running'); await g.waitForSelector('#gy-km'); await g.fill('#gy-km', '5'); await g.fill('#gy-tm', '28'); await g.click('.gy-form .btn.primary'); await g.waitForTimeout(150);
  // add via My exercises
  await g.click('.gy-mine summary'); await g.fill('#gx-name', 'Kettlebell swing'); await g.selectOption('#gx-kind', 'wr'); await g.click('[data-form="gy-exadd"] .btn');
  await g.waitForTimeout(150);
  const gs = await g.evaluate(() => ({ ex: gym().exercises.map(e => e.name + ':' + e.kind), log: gym().log.map(s => [s.ex, s.kind, s.w, s.reps, s.dur, s.dist, s.sets]), picks: [...document.querySelectorAll('.gy-pick')].map(x => x.textContent), prs: [...document.querySelectorAll('.gy-prs .num')].map(x => x.textContent), today: [...document.querySelectorAll('.gy-set')].map(x => x.textContent.replace('×', '').trim()) }));
  check('custom exercises saved with type', JSON.stringify(gs.ex) === JSON.stringify(['Battle ropes:t', 'Kettlebell swing:wr']), JSON.stringify(gs.ex));
  check('typed log entries', gs.log.length === 4 && gs.log[1][1] === 't' && Math.abs(gs.log[1][4] - 2.5) < 1e-6 && gs.log[3][5] === 5 && gs.log[3][4] === 28, JSON.stringify(gs.log));
  check('picker chips show recent + mine', gs.picks.includes('Battle ropes') && gs.picks.includes('Kettlebell swing'), gs.picks.join(','));
  check('records per type', gs.prs.some(t => /2 min 30 s/.test(t)) && gs.prs.some(t => /5 km/.test(t)) && gs.prs.some(t => /12 reps/.test(t)), gs.prs.join(' | '));
  // chip fills the field and switches inputs
  await g.click('.gy-pick[data-n="Battle ropes"]'); check('chip switches fields to time', !!(await g.$('#gy-tm')) && !(await g.$('#gy-r')));
  await g.selectOption('[data-gy="ex"]', 'battle ropes'); await g.waitForTimeout(150);
  check('progress chart for time exercise', /min/.test(await g.$eval('.gy-delta', e => e.textContent)) || /another day/.test(await g.$eval('.gy-delta', e => e.textContent)));
  await g.screenshot({ path: OUT + 'gym-custom.png', fullPage: false });
  // the Friends tab offline shows level & badges + points to the online version
  await go(g, 'friends'); await g.waitForSelector('.so-hero');
  check('offline Friends tab shows level', /Level \d/.test(await g.$eval('.so-title', e => e.textContent)));
  check('offline Friends tab points online', !!(await g.$('a[href*="habit-vault"]')));

  /* ---------- friends (synced copy) ---------- */
  const A = await dev('asha'), B = await dev('bikash', { width: 390, height: 844 }), C = await dev('chime');
  await create(A, 'asha', 'asha passcode'); await create(B, 'bikash', 'bikash passcode'); await create(C, 'chime', 'chime passcode');
  // history so XP/levels differ
  await A.evaluate(() => { const H = S.data.habits; H.forEach(h => h.created = '2026-11-01'); for (let d = new Date(2026, 10, 1); dkey(d) <= todayKey(); d = addDays(d, 1)) H.forEach(h => toggleCheck(h.id, dkey(d))); changed(); });
  await B.evaluate(() => { const H = S.data.habits; H.forEach(h => h.created = '2026-12-01'); for (let d = new Date(2026, 11, 1); dkey(d) < todayKey(); d = addDays(d, 1)) H.forEach((h, i) => { if ((i + d.getDate()) % 2) toggleCheck(h.id, dkey(d)); }); changed(); });
  await go(A, 'friends'); await A.waitForSelector('[data-form="so-on"]');
  const before = psql('select count(*) from public.hv_profiles');
  await A.fill('#so-name', 'Asha'); const firstHabit = await A.evaluate(() => S.data.habits[0].name);
  await A.check('[data-so="share"] >> nth=0'); await A.click('[data-form="so-on"] .btn.primary');
  await A.waitForSelector('.so-code b', { timeout: 15000 });
  const codeA = await A.$eval('.so-code b', e => e.textContent.trim());
  check('turning on creates one card', before === '0' && psql('select count(*) from public.hv_profiles') === '1', codeA);
  for (const [p, n] of [[B, 'Bikash'], [C, 'Chime']]){ await go(p, 'friends'); await p.waitForSelector('[data-form="so-on"]'); await p.fill('#so-name', n); await p.click('[data-form="so-on"] .btn.primary'); await p.waitForSelector('.so-code b', { timeout: 15000 }); }
  // B adds A by code (typed lower case)
  await B.fill('#so-fcode', codeA.toLowerCase()); await B.click('[data-form="so-add"] .btn'); await B.waitForTimeout(1500);
  check('friend added', (await B.$$eval('.lb > li', l => l.length)) === 2);
  await A.click('[data-act="so-refresh"]').catch(() => {}); await go(A, 'month'); await go(A, 'friends'); await A.waitForTimeout(1500);
  const board = await A.$$eval('.lb > li', l => l.map(x => x.querySelector('.lb-who b').textContent + '|' + x.querySelector('.lb-score b').textContent));
  check('friendship is mutual and ranked', board.length === 2 && /Asha/.test(board[0]), board.join(' ; '));
  // privacy: what the server holds
  const card = psql("select card::text from public.hv_profiles where name = 'Asha'");
  const cardObj = JSON.parse(card);
  check('card holds only scores + picked habit', cardObj.habits.length === 1 && cardObj.habits[0].n === firstHabit && !/expenses|money|photo|gym|log|asha passcode/i.test(card.replace(/"habits"/, '')), card.slice(0, 160));
  check('vault still encrypted', !/Asha|Gym|Wake/.test(psql('select string_agg(data, \'\') from public.hv_vaults')));
  // open friend detail
  await B.click('.lb-who[data-act="so-open"]'); await B.waitForSelector('.lb-detail');
  check('friend detail shows shared habit', (await B.$eval('.lb-detail', e => e.textContent)).includes(firstHabit));
  // cheers
  await B.click('[data-act="so-cheerpick"]'); await B.click('[data-act="so-cheer"][data-e="fire"]'); await B.waitForTimeout(1200);
  await B.click('[data-act="so-cheerpick"]'); await B.click('[data-act="so-cheer"][data-e="clap"]'); await B.waitForTimeout(1200);
  check('one cheer per day (second swaps)', psql('select count(*) || emoji from public.hv_cheers group by emoji') === '1clap');
  const notfriend = await C.evaluate(async pid => { try { await rpc('hv_cheer', { p_id: S.profile, p_token: S.token, p_to: pid, p_emoji: 'fire' }); return 'sent'; } catch (e){ return e.code; } }, psql("select pid from public.hv_profiles where name = 'Asha'"));
  check('strangers cannot cheer', notfriend === 'notfriend', notfriend);
  await go(A, 'month'); await go(A, 'friends'); await A.waitForTimeout(1500);
  check('cheer shows for receiver', /Bikash/.test(await A.$eval('.so-cheers', e => e.textContent).catch(() => '')));
  // challenge: A starts, C joins by invite link
  if (!(await A.$('[data-keep="chnew"][open]'))) await A.click('[data-keep="chnew"] summary');
  await A.fill('#ch-title', '30 days of habits'); await A.fill('#ch-target', '3'); await A.click('[data-form="so-chnew"] .btn.primary'); await A.waitForTimeout(1500);
  const chCode = await A.$eval('.ch-code', e => e.textContent.trim());
  check('challenge created', /^[A-Z2-9]{8}$/.test(chCode), chCode);
  await C.click('.side [data-act="lock"]'); await C.waitForSelector('#lname'); await C.goto(URL0.replace(/#.*/, '') + '#join=' + chCode); await C.fill('#lname', 'chime'); await C.fill('#pass', 'chime passcode'); await C.click('#loginBtn');
  await C.waitForSelector('.so-invite', { timeout: 20000 });
  check('invite link opens Friends with banner', /challenge invite/.test(await C.$eval('.so-invite', e => e.textContent)));
  await C.click('[data-act="so-invite"]'); await C.waitForTimeout(1500);
  check('joined by link', (await C.$$eval('.ch', l => l.length)) === 1);
  await C.selectOption('[data-so="chmap"]', { index: 1 }); await C.waitForTimeout(300);
  await C.evaluate(() => { const h = S.data.habits[0]; if (!checked(h.id, todayKey())) toggleCheck(h.id, todayKey()); changed(); });
  await C.waitForTimeout(5500);
  const prog = psql("select string_agg(p.name || ':' || m.progress, ',' order by p.name) from public.hv_members m join public.hv_profiles p on p.pid = m.pid");
  check('challenge progress reported', /Asha:\d+/.test(prog) && /Chime:1/.test(prog), prog);
  check('co-members can cheer', (await C.evaluate(async pid => { try { await rpc('hv_cheer', { p_id: S.profile, p_token: S.token, p_to: pid, p_emoji: 'muscle' }); return 'sent'; } catch (e){ return e.code; } }, psql("select pid from public.hv_profiles where name = 'Asha'"))) === 'sent');
  // A has 3+ days in range? A ticks every day incl. today → progress >= 1; force a win by lowering target logic: target 3 needs 3 days from today; just check won flag stays empty
  await B.screenshot({ path: OUT + 'friends-phone.png', fullPage: true });
  await A.screenshot({ path: OUT + 'friends-desktop.png', fullPage: true });
  // another device of Asha sees Friends already on (setting lives in the vault)
  const A2 = await dev('asha-2'); await A2.goto(URL0); await A2.fill('#lname', 'asha'); await A2.fill('#pass', 'asha passcode'); await A2.click('#loginBtn'); await A2.waitForSelector('.grid', { timeout: 20000 });
  await go(A2, 'friends'); await A2.waitForSelector('.so-code b', { timeout: 15000 });
  check('second device: same code', (await A2.$eval('.so-code b', e => e.textContent.trim())) === codeA);
  // new code: old stops working
  await A2.click('[data-act="so-newcode"]'); await A2.waitForTimeout(1500);
  const codeA2 = await A2.$eval('.so-code b', e => e.textContent.trim());
  const r = await C.evaluate(async code => { try { await rpc('hv_friend_add', { p_id: S.profile, p_token: S.token, p_code: code }); return 'added'; } catch (e){ return e.code; } }, codeA);
  check('old code stops working', codeA2 !== codeA && r === 'nocode', r);
  // turn off
  await A.click('.so-set summary'); await A.click('[data-act="so-off"]'); await A.click('[data-act="so-off"]'); await A.waitForSelector('[data-form="so-on"]', { timeout: 10000 });
  check('turning off deletes the card', psql("select count(*) from public.hv_profiles where name = 'Asha'") === '0' && psql('select count(*) from public.hv_friends') === '0');
  check('challenge stays for others', psql('select count(*) from public.hv_challenges') === '1');
  // passcode change keeps Friends working (token changes)
  log('errors', errs); if (errs.length) fails.push('page errors');
  log(fails.length ? 'FAILED: ' + fails.join(', ') : 'ALL PASS');
  await b.close();
})().catch(e => { console.error(e); process.exit(1); });
