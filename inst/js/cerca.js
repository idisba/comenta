// Cerca en tots els documents (pàgina principal de les apps de Comenta)
// La carrega script_cerca() (R/cerca.R)
(function() {
  // Minúscules i sense accents
  function normalitzar(s) {
    return s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  }
  // Text normalitzat i, per a cada caràcter, la posició a l'original
  function mapa(text) {
    let n = '', m = [];
    for (let i = 0; i < text.length; i++) {
      const c = normalitzar(text[i]);
      for (let j = 0; j < c.length; j++) { n += c[j]; m.push(i); }
    }
    m.push(text.length);
    return { n: n, m: m };
  }
  const LLETRA = /[\p{L}\p{N}_]/u;

  // Aparicions del terme en un text: [[inici, fi), ...] en posicions originals
  window.comentaTrobar = function(text, terme, paraula) {
    const mp = mapa(text), t = normalitzar(terme), res = [];
    if (!t) return res;
    let i = mp.n.indexOf(t);
    while (i >= 0) {
      const f = i + t.length;
      let ok = true;
      if (paraula) {
        if (i > 0 && LLETRA.test(mp.n[i - 1])) ok = false;
        if (f < mp.n.length && LLETRA.test(mp.n[f])) ok = false;
      }
      if (ok) res.push([mp.m[i], mp.m[f - 1] + 1]);
      i = mp.n.indexOf(t, ok ? f : i + 1);
    }
    return res;
  };

  // Mateixes exclusions que XPATH_TEXT_CERCA (R) + la interfície de Comenta
  const EXCLOSOS = 'script, style, noscript, template, nav, textarea, button, #TOC, ' +
    '#quarto-sidebar, #quarto-margin-sidebar, #quarto-header, .contenidor-notes, ' +
    '.toolbar-wrapper-anotar, .toolbar-interpret, .modal-resultat-interpret, ' +
    '.overlay-modal-resultat, .annotation-editor';

  window.comentaTreureMarques = function(doc) {
    doc.querySelectorAll('mark.comenta-cerca').forEach(mk => {
      const pare = mk.parentNode;
      pare.replaceChild(doc.createTextNode(mk.textContent), mk);
      pare.normalize();
    });
  };

  // Marcar totes les aparicions dins d'arrel; retorna les marques en ordre
  window.comentaMarcar = function(arrel, cerca) {
    const doc = arrel.ownerDocument;
    window.comentaTreureMarques(doc);
    if (!doc.getElementById('comenta-cerca-estil')) {
      const estil = doc.createElement('style');
      estil.id = 'comenta-cerca-estil';
      estil.textContent = 'mark.comenta-cerca { background: #ffe066; color: inherit; padding: 0; }' +
        ' mark.comenta-cerca.actual { background: #ff9632; outline: 2px solid #ff9632; }';
      doc.head.appendChild(estil);
    }
    const walker = doc.createTreeWalker(arrel, NodeFilter.SHOW_TEXT, {
      acceptNode: n => (!n.nodeValue.trim() || (n.parentElement && n.parentElement.closest(EXCLOSOS)))
        ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT
    });
    const nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);

    const marques = [];
    nodes.forEach(node => {
      const llocs = window.comentaTrobar(node.nodeValue, cerca.terme, cerca.paraula);
      const delNode = [];
      // De darrere cap endavant: les posicions anteriors no canvien
      for (let x = llocs.length - 1; x >= 0; x--) {
        const mig = node.splitText(llocs[x][0]);
        mig.splitText(llocs[x][1] - llocs[x][0]);
        const mk = doc.createElement('mark');
        mk.className = 'comenta-cerca';
        mig.parentNode.replaceChild(mk, mig);
        mk.appendChild(mig);
        delNode.unshift(mk);
      }
      marques.push(...delNode);
    });
    return marques;
  };

  // Destacar la k-èsima marca i fer-hi scroll
  window.comentaEnfocar = function(marques, k) {
    if (!marques.length) return false;
    const objectiu = marques[Math.min(Math.max(k || 1, 1), marques.length) - 1];
    objectiu.classList.add('actual');
    objectiu.scrollIntoView({ block: 'center' });
    return true;
  };

  // Anar a un resultat: espera que l'iframe del document (data-doc) estigui llest
  // cerca: { doc, tipus: 'html'|'pdf', terme, k, pagina, paraula }
  window.comentaAnarCerca = function(cerca) {
    let intents = 0;
    (function provar() {
      let fet = false;
      try {
        const f = [...document.querySelectorAll('iframe[data-doc]')].find(x => x.dataset.doc === cerca.doc);
        const w = f && f.contentWindow;
        if (cerca.tipus === 'pdf') {
          if (w && w.comentaPdfLlest && w.comentaRessaltarPdf) {
            w.comentaRessaltarPdf(cerca);
            fet = true;
          }
        } else if (w && w.location.href === 'about:srcdoc' &&
                   f.contentDocument.readyState === 'complete' && f.contentDocument.body) {
          window.comentaEnfocar(window.comentaMarcar(f.contentDocument.body, cerca), cerca.k);
          fet = true;
        }
      } catch (e) {
        console.warn('Cerca:', e);
      }
      if (!fet && ++intents < 80) setTimeout(provar, 250);
    })();
  };

  // Treure les marques del document visible
  window.comentaNetejarCerca = function() {
    document.querySelectorAll('iframe[data-doc]').forEach(f => {
      try { window.comentaTreureMarques(f.contentDocument); } catch (e) {}
    });
  };

  // Enter al camp de cerca = Buscar (el camp no és un input de Shiny)
  $(document).on('keydown', '#cerca_text', function(e) {
    if (e.key === 'Enter') { e.preventDefault(); $('#cerca_executar').click(); }
  });
  $(document).on('click', '#cerca_executar', function() {
    Shiny.setInputValue('cerca_terme', $('#cerca_text').val() || '', { priority: 'event' });
  });
})();
