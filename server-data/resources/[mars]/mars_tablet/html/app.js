(() => {
  const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'mars_tablet';
  const $ = (id) => document.getElementById(id);
  const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const money = (n) => (n < 0 ? '−$' : '$') + Math.abs(Math.round(n || 0)).toLocaleString('en-US');
  const post = (name, data) => fetch(`https://${RES}/${name}`, { method: 'POST', body: JSON.stringify(data || {}) }).then((r) => r.json()).catch(() => ({ ok: false, msg: 'No answer.' }));
  const call = (app, action, data) => post('call', { app, action, data });
  let IMG = 'nui://ox_inventory/web/images/';
  const img = (item) => `<img src="${IMG}${esc(item)}.png" onerror="this.onerror=null;this.src='data:image/svg+xml;utf8,${encodeURIComponent(BOX)}'">`;
  const BOX = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#8b93a7" stroke-width="1.6"><path d="M21 8 12 3 3 8v8l9 5 9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/></svg>';

  const icons = {
    wrench: '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.6 2.6-2.4-.6-.6-2.4z"/>',
    dash: '<path d="M3 13h8V3H3zM13 21h8V11h-8zM3 21h8v-6H3zM13 3v6h8V3z"/>',
    tag: '<path d="M20.6 13.4 13.4 20.6a2 2 0 0 1-2.8 0L3 13V3h10l7.6 7.6a2 2 0 0 1 0 2.8z"/><circle cx="7.5" cy="7.5" r="1.5"/>',
    box: '<path d="M21 8 12 3 3 8v8l9 5 9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/>',
    gear: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"/>',
    truck: '<path d="M1 3h15v13H1zM16 8h4l3 3v5h-7z"/><circle cx="5.5" cy="18.5" r="2.5"/><circle cx="18.5" cy="18.5" r="2.5"/>',
    users: '<path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.9M16 3.1a4 4 0 0 1 0 7.8"/>',
    bank: '<path d="M3 21h18M3 10h18M5 6l7-3 7 3M4 10v11M20 10v11M8 14v3M12 14v3M16 14v3"/>',
    list: '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',
  };
  const svg = (k, c = 'currentColor', w = 18) => `<svg viewBox="0 0 24 24" width="${w}" height="${w}" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${icons[k] || icons.box}</svg>`;

  // small dialog inside the tablet (the game browser has no prompt/confirm)
  function ask(title, text, input) {
    return new Promise((resolve) => {
      const m = document.createElement('div');
      m.className = 'modal';
      m.innerHTML = `<div class="mbox"><h3>${esc(title)}</h3><p class="muted">${esc(text || '')}</p>
        ${input ? (input.options ? `<select class="minput">${input.options.map((o, i) => `<option value="${i}">${esc(o)}</option>`).join('')}</select>`
          : `<input class="minput" inputmode="numeric" value="${esc(input.value ?? '')}">`) : ''}
        <div class="mbtns"><button class="btn ghost" data-a="no">Cancel</button><button class="btn" data-a="yes">OK</button></div></div>`;
      document.querySelector('.screen').appendChild(m);
      const field = m.querySelector('.minput'); if (field) field.focus();
      const done = (yes) => { const v = field ? field.value : true; m.remove(); resolve(yes ? v : null); };
      m.querySelector('[data-a=yes]').onclick = () => done(true);
      m.querySelector('[data-a=no]').onclick = () => done(false);
      m.addEventListener('keyup', (e) => { if (e.key === 'Enter') done(true); e.stopPropagation(); });
    });
  }

  function toast(msg, ok = true) {
    const t = $('toast'); t.textContent = (ok ? '✓  ' : '✕  ') + msg;
    t.style.borderColor = ok ? 'rgba(34,197,94,.4)' : 'rgba(239,68,68,.5)'; t.style.color = ok ? '#bbf7d0' : '#fecaca';
    t.classList.add('on'); clearTimeout(t._t); t._t = setTimeout(() => t.classList.remove('on'), 2400);
  }

  // ── home ──
  function openHome(data) {
    $('tm').classList.remove('open'); $('home').style.display = '';
    const h = new Date().getHours();
    $('hello').textContent = `${h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening'}, ${data.name}`;
    $('who').textContent = [data.job, data.grade].filter(Boolean).join(' · ');
    $('apps').innerHTML = data.apps.map((a) =>
      `<div class="app ${a.open ? '' : 'locked'}" data-app="${esc(a.id)}" data-open="${a.open ? 1 : 0}"><div class="icon" style="background:${a.color}">${svg(a.icon, a.id === 'toolmaster' ? '#1a1205' : '#fff', 42)}</div><span>${esc(a.label)}</span>${a.note ? `<small>${esc(a.note)}</small>` : ''}</div>`).join('');
    document.querySelectorAll('.app').forEach((el) => { el.onclick = () => { if (el.dataset.open === '1' && el.dataset.app === 'toolmaster') TM.open(); }; });
  }

  // ── Tool Master app ──
  const TM = (() => {
    const pages = [
      { id: 'dashboard', label: 'Dashboard', icon: 'dash' }, { id: 'prices', label: 'Prices', icon: 'tag' },
      { id: 'stock', label: 'Stock', icon: 'box' }, { id: 'workshop', label: 'Workshop', icon: 'gear' },
      { id: 'orders', label: 'Pickup orders', icon: 'truck' }, { id: 'staff', label: 'Staff', icon: 'users' },
      { id: 'bank', label: 'Bank', icon: 'bank' }, { id: 'activity', label: 'Activity', icon: 'list' },
    ];
    let me = null, current = 'dashboard';
    const allowed = () => pages.filter((p) => me && me.rank >= (me.need[p.id] ?? 0));
    const main = () => $('main');
    const head = (title, sub, right = '') => `<div class="head"><div><h2>${title}</h2><p>${sub}</p></div>${right}</div>`;

    async function open() {
      me = await call('toolmaster', 'me');
      if (!me || me.rank === undefined || me.rank === null) return toast((me && me.msg) || 'You do not work at Tool Master.', false);
      $('home').style.display = 'none'; $('tm').classList.add('open');
      $('tmLogo').innerHTML = svg('wrench', '#1a1205', 22);
      $('meName').textContent = me.name; $('meAvatar').textContent = (me.name || '?')[0];
      $('meRank').textContent = `${me.rankName} · ${me.onduty ? 'On duty' : 'Off duty'}`;
      if (!allowed().find((p) => p.id === current)) current = allowed()[0].id;
      show(current);
    }

    function nav() {
      $('nav').innerHTML = allowed().map((p) => `<button class="${p.id === current ? 'on' : ''}" data-p="${p.id}">${svg(p.icon)}${p.label}</button>`).join('');
      document.querySelectorAll('#nav button').forEach((b) => { b.onclick = () => show(b.dataset.p); });
    }

    async function show(id) {
      current = id; nav(); main().scrollTop = 0;
      main().innerHTML = '<div class="loading">Loading…</div>';
      try { await render[id](); } catch (e) { main().innerHTML = `<div class="empty">Could not load this page.</div>`; }
    }

    const render = {
      async dashboard() {
        const d = await call('toolmaster', 'dashboard');
        const max = Math.max(1, ...d.week.map((w) => Math.abs(w.profit)));
        main().innerHTML = head('Today', d.staffed ? 'The yard is open: player prices at the counter' : 'Nobody in the yard: the NPC buys at city prices',
          `<span class="pill ${d.staffOn ? 'live' : ''}">${d.staffOn} staff on duty</span>`) + `
          <div class="cards">
            <div class="card"><div class="k">Sales</div><div class="v money">${money(d.sales)}</div></div>
            <div class="card"><div class="k">Bought from players</div><div class="v money">${money(d.bought)}</div><div class="d">${d.deals} deals</div></div>
            <div class="card"><div class="k">Profit</div><div class="v money ${d.profit >= 0 ? 'up' : 'down'}">${money(d.profit)}</div><div class="d">after ${money(d.commissions)} commissions &amp; repairs</div></div>
            <div class="card"><div class="k">Account</div><div class="v money">${money(d.balance)}</div><div class="d">yard money</div></div>
          </div>
          <div class="grid2">
            <div class="box"><h3>Profit this week <small>$ per day</small></h3><div class="bars">${d.week.map((w) =>
              `<div><i style="height:${Math.max(3, Math.abs(w.profit) / max * 100)}%;${w.profit < 0 ? 'background:linear-gradient(180deg,#fca5a5,#ef4444)' : ''}"></i><span>${w.day}</span></div>`).join('')}</div></div>
            <div class="box"><h3>Right now</h3><div class="list">
              <div class="row"><span class="dot" style="background:var(--accent)"></span>Cars waiting to dismantle<b class="right">${d.queue} / ${d.queueMax}</b></div>
              <div class="row"><span class="dot" style="background:var(--blue)"></span>Recycler<b class="right">${d.recycler} / ${d.recyclerMax} slots</b></div>
              <div class="row"><span class="dot" style="background:var(--violet)"></span>Open pickup orders<b class="right">${d.orders}</b></div>
              <div class="row"><span class="dot" style="background:var(--red)"></span>Low stock<b class="right">${d.low.length ? esc(d.low.join(', ')) : 'nothing'}</b></div>
            </div></div>
          </div>`;
      },

      async prices() {
        const list = await call('toolmaster', 'prices');
        const cats = [['all', 'All'], ['car', 'Scrap cars'], ['part', 'Car parts'], ['mat', 'Materials'], ['kit', 'Kits & tools']];
        main().innerHTML = head('Prices', 'What the yard pays players, and what it charges them', '<button class="btn" id="savePrices">Save prices</button>') +
          `<div class="tabs" id="ptabs">${cats.map(([c, l], i) => `<button class="${i ? '' : 'on'}" data-c="${c}">${l}</button>`).join('')}</div>
          <div class="box" style="padding:6px 10px"><table><thead><tr><th>Item</th><th>We buy at</th><th>We sell at</th><th>Margin</th><th>Limit</th></tr></thead><tbody>${list.map((i) => `
            <tr data-cat="${i.cat}" data-item="${esc(i.item)}" data-cap="${i.cap}"><td><div class="item">${img(i.cat === 'car' ? 'scrap_car' : i.item)}${esc(i.label)}</div></td>
            <td>${i.buy == null ? '<span class="muted">—</span>' : `<input class="price" data-k="buy" value="${i.buy}">`}</td>
            <td>${i.sell == null ? '<span class="muted">—</span>' : `<input class="price" data-k="sell" value="${i.sell}">`}</td>
            <td class="m">${i.buy != null && i.sell != null ? `<span class="tag g">+$${i.sell - i.buy}</span>` : '<span class="muted">—</span>'}</td>
            <td class="hint h">max $${i.cap}</td></tr>`).join('')}</tbody></table></div>
          <div class="note">ⓘ &nbsp;Sell price can never be lower than buy price, and every price has a city limit. This stops anyone from emptying the yard's account.</div>`;
        document.querySelectorAll('#ptabs button').forEach((b) => b.onclick = () => {
          document.querySelectorAll('#ptabs button').forEach((x) => x.classList.remove('on')); b.classList.add('on');
          document.querySelectorAll('tbody tr').forEach((tr) => { tr.style.display = b.dataset.c === 'all' || tr.dataset.cat === b.dataset.c ? '' : 'none'; });
        });
        const check = (tr) => {
          const cap = +tr.dataset.cap, b = tr.querySelector('[data-k=buy]'), s = tr.querySelector('[data-k=sell]'), h = tr.querySelector('.h'), m = tr.querySelector('.m');
          let bad = '';
          [b, s].forEach((x) => x && x.classList.remove('bad'));
          if (b && +b.value > cap) { bad = `Too high – max $${cap}`; b.classList.add('bad'); }
          if (s && +s.value > cap) { bad = `Too high – max $${cap}`; s.classList.add('bad'); }
          if (b && s && +s.value < +b.value) { bad = 'Sell must be ≥ buy'; s.classList.add('bad'); }
          h.textContent = bad || `max $${cap}`; h.className = 'hint h' + (bad ? ' bad' : '');
          if (b && s) { const d = +s.value - +b.value; m.innerHTML = `<span class="tag ${d >= 0 ? 'g' : 'r'}">${d >= 0 ? '+' : '−'}$${Math.abs(d)}</span>`; }
          return !bad;
        };
        document.querySelectorAll('input.price').forEach((x) => x.oninput = () => check(x.closest('tr')));
        $('savePrices').onclick = async () => {
          const data = {}; let ok = true;
          document.querySelectorAll('tbody tr').forEach((tr) => {
            ok = check(tr) && ok;
            const b = tr.querySelector('[data-k=buy]'), s = tr.querySelector('[data-k=sell]');
            data[tr.dataset.item] = { buy: b ? +b.value : null, sell: s ? +s.value : null };
          });
          if (!ok) return toast('Fix the red prices first.', false);
          const r = await call('toolmaster', 'savePrices', data); toast(r.msg, r.ok);
        };
      },

      async stock() {
        const list = await call('toolmaster', 'stock');
        const canTake = me.rank >= (me.need.stockTake ?? 2);
        const total = list.reduce((a, s) => a + s.count, 0);
        const cats = [['all', 'All'], ['part', 'Car parts'], ['mat', 'Materials'], ['kit', 'Kits & tools']];
        main().innerHTML = head('Stock', 'Everything in the yard\'s warehouse', `<span class="pill">${total.toLocaleString('en-US')} items</span>`) +
          `<div class="tabs" id="stabs">${cats.map(([c, l], i) => `<button class="${i ? '' : 'on'}" data-c="${c}">${l}</button>`).join('')}</div>
          <div class="box" style="padding:6px 10px"><table><thead><tr><th>Item</th><th>In stock</th><th>Value</th><th></th></tr></thead><tbody>${list.map((s) => `
            <tr data-cat="${s.cat}"><td><div class="item">${img(s.item)}${esc(s.label)} ${s.cat === 'kit' && s.count < 5 ? '<span class="tag r">Low</span>' : ''}</div></td>
            <td><b>${s.count}</b></td><td class="money">${money(s.value)}</td>
            <td style="text-align:right">${canTake && s.count > 0 ? `<button class="btn ghost sm" data-take="${esc(s.item)}" data-max="${s.count}">Take</button>` : ''}</td></tr>`).join('')}</tbody></table></div>
          ${canTake ? '<p class="hint" style="margin-top:10px">Take puts items in your pocket. It is written in Activity with your name.</p>' : ''}`;
        document.querySelectorAll('#stabs button').forEach((b) => b.onclick = () => {
          document.querySelectorAll('#stabs button').forEach((x) => x.classList.remove('on')); b.classList.add('on');
          document.querySelectorAll('tbody tr').forEach((tr) => { tr.style.display = b.dataset.c === 'all' || tr.dataset.cat === b.dataset.c ? '' : 'none'; });
        });
        document.querySelectorAll('[data-take]').forEach((b) => b.onclick = async () => {
          const v = await ask('Take from stock', `How many? (max ${b.dataset.max})`, { value: 1 });
          const n = parseInt(v || '0', 10);
          if (!n) return;
          const r = await call('toolmaster', 'stockTake', { item: b.dataset.take, count: n }); toast(r.msg, r.ok); if (r.ok) show('stock');
        });
      },

      async workshop() {
        const w = await call('toolmaster', 'workshop');
        const rec = w.jobs.filter((j) => j.kind === 'recycle'), craft = w.jobs.filter((j) => j.kind === 'craft');
        const rows = (list) => list.length ? list.map((j) => `<tr><td>${esc(j.label)}</td><td class="muted">${esc(j.gives)}</td><td>${esc(j.by)}</td>
          <td>${j.left > 0 ? `<span class="tag o">${Math.floor(j.left / 60)}:${String(j.left % 60).padStart(2, '0')}</span>` : '<span class="tag g">Ready</span>'}</td></tr>`).join('')
          : '<tr><td colspan="4" class="empty">Nothing running.</td></tr>';
        main().innerHTML = head('Workshop', 'Dismantle bay, recycler and workbench') + `
          <div class="cards" style="grid-template-columns:repeat(3,1fr)">
            <div class="card"><div class="k">Dismantle bay</div><div class="v">${w.queue.length} / ${w.queueMax}</div><div class="d">${esc(w.queue.slice(0, 4).join(' · ') || 'no cars waiting')}</div></div>
            <div class="card"><div class="k">Recycler</div><div class="v">${rec.length} / ${w.recyclerMax}</div><div class="d">slots in use</div></div>
            <div class="card"><div class="k">Workbench</div><div class="v">${craft.length ? 'Working' : 'Ready'}</div><div class="d">Repair Kit, Advanced Repair Kit</div></div>
          </div>
          <div class="box" style="margin-top:14px"><h3>Recycler <small>parts → materials</small></h3><table><thead><tr><th>Parts</th><th>Gives</th><th>By</th><th>Status</th></tr></thead><tbody>${rows(rec)}</tbody></table></div>
          <div class="box" style="margin-top:14px"><h3>Workbench</h3><table><thead><tr><th>Making</th><th>Gives</th><th>By</th><th>Status</th></tr></thead><tbody>${rows(craft)}</tbody></table>
          <p class="hint" style="margin-top:10px">Work happens at the machines in the yard (Alt). Finished materials and kits go to the stock by themselves.</p></div>`;
      },

      async orders() {
        const o = await call('toolmaster', 'orders');
        const mins = Math.ceil(o.nextIn / 60);
        main().innerHTML = head('Pickup orders', 'Junk cars waiting for the flatbed', `<span class="pill">Next order in ~${mins} min</span>`) +
          (o.list.length ? `<div class="orders">${o.list.map((x) => `<div class="order">
            <div class="map"><i style="left:${30 + (Math.abs(x.x) % 40)}%;top:${25 + (Math.abs(x.y) % 50)}%"></i></div>
            <div><b>${esc(x.car)}</b><div class="muted" style="font-size:13px;margin-top:3px">${esc(x.where)}</div></div>
            <div style="display:flex;gap:6px;flex-wrap:wrap"><span class="tag g">+$${x.pay} commission</span>${x.status === 'taken' ? `<span class="tag b">${esc(x.by || '?')} is on it</span>` : ''}</div>
            ${x.status === 'open' ? `<button class="btn" data-take="${x.id}">Take order</button>` : '<button class="btn ghost" disabled style="opacity:.5">Taken</button>'}</div>`).join('')}</div>`
          : '<div class="box empty">No pickup orders right now.</div>') +
          '<div class="note">ⓘ &nbsp;Take a flatbed from the yard parking, load the car (Alt on the car), and unload it at the drop-off.</div>';
        document.querySelectorAll('[data-take]').forEach((b) => b.onclick = async () => {
          const r = await call('toolmaster', 'takeOrder', { id: +b.dataset.take }); toast(r.msg, r.ok); if (r.ok) show('orders');
        });
      },

      async staff() {
        const s = await call('toolmaster', 'staff');
        const ranks = ['Apprentice', 'Worker', 'Manager'];
        main().innerHTML = head('Staff', 'Hire, promote and pay your people', '<button class="btn" id="hire">+ Hire nearby player</button>') +
          `<div class="box" style="padding:6px 10px"><table><thead><tr><th>Name</th><th>Rank</th><th>Status</th><th>Today</th><th></th></tr></thead><tbody>${s.list.map((p) => `
            <tr><td><div class="item"><div class="avatar" style="width:30px;height:30px;border-radius:50%;background:var(--panel2);display:grid;place-items:center;font-weight:700">${esc((p.name || '?')[0])}</div>${esc(p.name)}</div></td>
            <td>${p.grade >= 3 ? '<span class="tag o">Owner</span>' : `<select class="price" data-grade="${esc(p.cid)}">${ranks.map((r, i) => `<option value="${i}" ${i === p.grade ? 'selected' : ''}>${r}</option>`).join('')}</select>`}</td>
            <td>${p.onduty ? '<span class="tag g">On duty</span>' : p.online ? '<span class="tag">Off duty</span>' : '<span class="tag">Offline</span>'}</td>
            <td class="muted">${p.today ? `${p.today} jobs` : '—'}</td>
            <td style="text-align:right">${p.grade >= 3 ? '' : `<button class="btn red sm" data-fire="${esc(p.cid)}" data-name="${esc(p.name)}">Fire</button>`}</td></tr>`).join('') || '<tr><td colspan="5" class="empty">No staff yet.</td></tr>'}</tbody></table></div>
          <div class="box" style="margin-top:14px"><h3>Commission <small>paid from the yard account, max $${s.max}</small></h3>
            <div style="display:flex;gap:24px;align-items:center;flex-wrap:wrap">
              <label class="muted">Per dismantled car &nbsp;<input class="price" id="cDis" value="${s.commission.dismantle}"></label>
              <label class="muted">Per pickup order &nbsp;<input class="price" id="cPick" value="${s.commission.pickup}"></label>
              <button class="btn ghost sm" id="saveComm">Save</button></div></div>`;
        document.querySelectorAll('[data-grade]').forEach((x) => x.onchange = async () => {
          const r = await call('toolmaster', 'setGrade', { cid: x.dataset.grade, grade: +x.value }); toast(r.msg, r.ok);
        });
        document.querySelectorAll('[data-fire]').forEach((b) => b.onclick = async () => {
          if (!(await ask('Fire', `Fire ${b.dataset.name}?`))) return;
          const r = await call('toolmaster', 'fire', { cid: b.dataset.fire }); toast(r.msg, r.ok); if (r.ok) show('staff');
        });
        $('saveComm').onclick = async () => {
          const r = await call('toolmaster', 'commission', { dismantle: +$('cDis').value, pickup: +$('cPick').value }); toast(r.msg, r.ok);
        };
        $('hire').onclick = async () => {
          const near = await call('toolmaster', 'nearby');
          if (!near.length) return toast('Stand next to the person you want to hire.', false);
          const v = await ask('Hire', 'Who do you want to hire? They have to accept.', { options: near.map((n) => n.name) });
          if (v === null) return;
          const pick = near[+v];
          if (!pick) return;
          toast(`Waiting for ${pick.name} to answer…`);
          const r = await call('toolmaster', 'hire', { id: pick.id }); toast(r.msg, r.ok); if (r.ok) show('staff');
        };
      },

      async bank() {
        const b = await call('toolmaster', 'bank');
        main().innerHTML = head('Bank', 'The yard\'s own account, separate from yours') + `
          <div class="bank">
            <div class="balance"><div class="k muted">Yard account</div><div class="v money">${money(b.balance)}</div><div class="muted" style="font-size:13px">Pays players and commissions. Sales go in here.</div>
              <div class="field"><input id="amt" placeholder="Amount" inputmode="numeric"><button class="btn" id="dep">Deposit</button><button class="btn ghost" id="wd">Withdraw</button></div></div>
            <div class="box"><h3>Last 7 days</h3><div class="list">
              <div class="row">Sales<b class="right up money">${money(b.sales)}</b></div>
              <div class="row">Bought from players<b class="right down money">${money(b.bought)}</b></div>
              <div class="row">Commissions<b class="right down money">${money(b.commissions)}</b></div>
              <div class="row">Flatbed repairs<b class="right down money">${money(b.repairs)}</b></div>
              <div class="row"><b>Profit</b><b class="right ${b.profit >= 0 ? 'up' : 'down'} money">${money(b.profit)}</b></div></div></div>
          </div>
          <div class="note">ⓘ &nbsp;Deposit takes money from your own bank account. Withdraw puts it into your bank account. If the yard account is empty, the yard can't buy anything.</div>`;
        const act = async (a) => { const r = await call('toolmaster', a, { amount: +$('amt').value }); toast(r.msg, r.ok); if (r.ok) show('bank'); };
        $('dep').onclick = () => act('deposit'); $('wd').onclick = () => act('withdraw');
      },

      async activity() {
        const rows = await call('toolmaster', 'activity');
        main().innerHTML = head('Activity', 'Last 50 deals and actions') +
          `<div class="box" style="padding:6px 10px"><table><thead><tr><th>Time</th><th>Who</th><th>What</th><th>Money</th></tr></thead><tbody>${rows.map((r) => `
            <tr><td class="muted">${esc(r.when)}</td><td>${esc(r.who)}</td><td>${esc(r.text)}</td>
            <td class="money ${r.amount > 0 ? 'up' : r.amount < 0 ? 'down' : 'muted'}">${r.amount ? money(r.amount) : (r.kind === 'npc' ? 'city money' : '—')}</td></tr>`).join('') || '<tr><td colspan="4" class="empty">Nothing yet.</td></tr>'}</tbody></table></div>`;
      },
    };

    return { open };
  })();

  // ── wiring ──
  const close = () => { $('root').classList.remove('open'); post('close'); };
  $('closeBtn').onclick = close;
  $('homeBtn').onclick = () => { $('tm').classList.remove('open'); $('home').style.display = ''; };
  document.addEventListener('keyup', (e) => { if (e.key === 'Escape' && $('root').classList.contains('open') && !document.querySelector('.modal')) close(); });
  // fit the tablet on small screens
  const fit = () => { const k = Math.min(1, window.innerWidth / 1300, window.innerHeight / 840); document.querySelector('.device').style.transform = `scale(${k})`; };
  window.addEventListener('resize', fit); fit();
  setInterval(() => { const d = new Date(); $('clock').textContent = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`; }, 1000);

  window.addEventListener('message', (e) => {
    const d = e.data || {};
    if (d.type === 'open') { IMG = d.images || IMG; $('root').classList.add('open'); openHome(d.data); }
    else if (d.type === 'close') $('root').classList.remove('open');
  });
})();
