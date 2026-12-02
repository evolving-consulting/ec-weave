/* Weave website visuals — tiny scene runner.
   - Scales each fixed-size .wv-frame to fit its .wv-stage container.
   - Runs an async scene in a loop, only while the stage is on screen.
   - With prefers-reduced-motion (or ?static in the URL), runs the scene once with no delays:
     the final frame, no loop. Use ?static to grab a poster/screenshot. */
(function () {
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches || /[?&]static\b/.test(location.search);
  if (reduce) document.documentElement.classList.add('wv-static');
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

  function fit(stage) {
    const frame = stage.querySelector('.wv-frame');
    const W = frame.offsetWidth, H = frame.offsetHeight;
    const k = Math.min(1, stage.clientWidth / W);
    frame.style.transform = `scale(${k})`;
    stage.style.height = H * k + 'px';
    stage._k = k;
  }

  function scene(stageSel, run) {
    const stage = document.querySelector(stageSel);
    const frame = stage.querySelector('.wv-frame');
    fit(stage);
    window.addEventListener('resize', () => fit(stage));
    if (document.fonts) document.fonts.ready.then(() => fit(stage));

    let visible = false, wake = null;
    new IntersectionObserver(([e]) => {
      visible = e.isIntersecting;
      if (visible && wake) { wake(); wake = null; }
    }, { threshold: 0.25 }).observe(stage);
    const whenVisible = () => (visible ? Promise.resolve() : new Promise((r) => (wake = r)));

    // Pointer
    const cur = document.createElement('div');
    cur.className = 'wv-cursor';
    cur.innerHTML = '<svg viewBox="0 0 24 24" width="22" height="22"><path d="M4 2l15 11-6.5 1.2L16 21l-3 1.4-3.4-6.8L4 20z" fill="#0f1d2e" stroke="#fff" stroke-width="1.4" stroke-linejoin="round"/></svg>';
    frame.appendChild(cur);

    const $ = (s) => frame.querySelector(s);
    const $$ = (s) => [...frame.querySelectorAll(s)];
    const t = {
      $, $$, frame, reduce,
      async wait(ms) { if (reduce) return; await whenVisible(); await sleep(ms); },
      pointAt(el, dx = 0, dy = 0) {
        const k = stage._k || 1, r = el.getBoundingClientRect(), f = frame.getBoundingClientRect();
        return [(r.left - f.left + r.width / 2) / k + dx, (r.top - f.top + r.height / 2) / k + dy];
      },
      async move(el, dx, dy) {
        if (reduce) return;
        const [x, y] = t.pointAt(typeof el === 'string' ? $(el) : el, dx, dy);
        cur.classList.add('show');
        cur.style.transform = `translate(${x - 4}px, ${y - 2}px)`;
        await t.wait(750);
      },
      async click(el, dx, dy) {
        const node = typeof el === 'string' ? $(el) : el;
        await t.move(node, dx, dy);
        if (reduce) return;
        cur.classList.remove('click'); void cur.offsetWidth; cur.classList.add('click');
        node.classList.add('press');
        await t.wait(140);
        node.classList.remove('press');
        await t.wait(160);
      },
      hideCursor() { cur.classList.remove('show'); },
      async type(el, text, speed = 45) {
        const node = typeof el === 'string' ? $(el) : el;
        if (reduce) { node.textContent = text; return; }
        node.textContent = '';
        for (const ch of text) { node.textContent += ch; await t.wait(speed); }
      },
      async toast(msg, ms = 2200) {
        if (reduce) return;
        let el = $('.toast');
        if (!el) { el = document.createElement('div'); el.className = 'toast'; frame.appendChild(el); }
        el.innerHTML = '<span class="d">✓</span><span></span>';
        el.lastChild.textContent = msg;
        el.classList.add('show');
        await t.wait(ms);
        el.classList.remove('show');
      },
      clearToast() { const el = $('.toast'); if (el) el.classList.remove('show'); },
    };

    (async function loop() {
      await whenVisible();
      do {
        await run(t);
        if (reduce) break;
        await t.wait(2600);
        t.hideCursor();
        t.clearToast();
      } while (true);
    })();
  }

  window.WeaveVisual = { scene };
})();
