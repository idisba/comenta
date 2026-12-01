library(Comenta)
# ============================================================
# AnotaR - Versió PÚBLICA
# Per destinataris externs - Sense persistència al servidor
# ============================================================

library(shiny)
library(bs4Dash)
library(jsonlite)
library(httr)
library(shinyjs)
library(htmltools)
library(base64enc)
options(shiny.maxRequestSize=30*1024^2)

# Carregar helpers d'IA (ja disponibles via library(Comenta))
ia_gemini_disponible <- gemini_disponible()
if (ia_gemini_disponible) {
  cat("✓ Gemini AI disponible\n")
}

ia_ollama_disponible <- ollama_disponible()
if (ia_ollama_disponible) {
  cat("✓ Ollama AI disponible\n")
} else {
  cat("⚠️ Ollama no disponible (opcional)\n")
}

# Variables globals de sessió (en memòria, no es guarden)
# Cada usuari té la seva pròpia sessió independent

# JavaScript per anotacions interactives
JS_VISOR_LIVE <- "
<style>
    p, h1, h2, h3, h4, h5, h6, li, table, .plotly-graph-div, figure {
        position: relative; cursor: pointer; transition: background 0.15s; padding: 5px; margin: 8px 0;
    }
    p:hover, h1:hover, h2:hover, h3:hover, h4:hover, h5:hover, h6:hover, li:hover, table:hover, .plotly-graph-div:hover, figure:hover {
        background-color: rgba(52, 152, 219, 0.08);
        border-left: 3px solid #3498db;
    }
    /* Estils específics per taules */
    td, th {
        min-width: 100px;
        vertical-align: top;
        padding: 8px;
    }
    table {
        position: relative;
        cursor: pointer;
        border-collapse: collapse;
        margin: 10px 0;
    }
    /* Estil per comentaris de taules - apareixen just després */
    table + .contenidor-notes {
        display: block !important;
        position: static !important;
        margin: 0 0 20px 0 !important;
        padding: 15px 20px;
        background: linear-gradient(to right, #f0fdf4 0%, #ffffff 100%);
        border-left: 4px solid #10b981;
        border-radius: 0 8px 8px 0;
        box-shadow: 0 2px 8px rgba(0,0,0,0.08);
        transform: none !important;
        left: auto !important;
        top: auto !important;
        z-index: auto !important;
        max-width: 100% !important;
        min-width: 0 !important;
    }
    table + .contenidor-notes .nota-flotant-hyp {
        background: white;
        padding: 12px 16px;
        border-radius: 6px;
        border: 1px solid #d1fae5;
        margin: 8px 0;
    }
    table td, table th {
        padding: 8px;
    }
    /* Estils específics per gràfics */
    .plotly-graph-div, figure {
        min-height: 50px;
        border: 1px dashed transparent;
    }
    .plotly-graph-div:hover, figure:hover {
        border: 1px dashed #3498db;
    }
    .plotly-graph-div .contenidor-notes, figure .contenidor-notes {
        position: relative;
        z-index: 100; /* Sobre el gràfic */
        background: rgba(255, 255, 255, 0.95);
        margin-top: 10px;
        padding: 10px;
        border-radius: 55px;
        box-shadow: 0 2px 8px rgba(0,0,0,0.15);
    }
    .contenidor-notes {
        display: block; margin-top: 8px; padding-left: 12px;
        border-left: 3px solid #e74c3c; background: #fff9f9;
    }
    .nota-flotant-hyp {
        border: 1px solid #e2e8f0; border-radius: 6px;
        padding: 8px 12px; background: #ffffff; margin: 5px 0;
        box-shadow: 0 2px 4px rgba(0,0,0,0.08); color: #2c3e50;
        font-size: 13px; font-family: sans-serif; display: block;
    }
    .nota-flotant-hyp:hover { background: #f8f9fa; cursor: pointer; }
    .nota-usuari {
        font-size: 11px; color: #dc3545; font-weight: 600;
        font-style: italic; margin-bottom: 4px; display: block;
    }
    .textarea-simple {
        width: 100%; min-width: 400px; min-height: 80px; font-family: sans-serif;
        font-size: 14px; resize: vertical; border: 1px solid #cbd5e1;
        border-radius: 4px; padding: 8px; outline: none;
        box-sizing: border-box; line-height: 1.5;
    }
    .textarea-simple:focus { border-color: #3498db; box-shadow: 0 0 0 3px rgba(52, 152, 219, 0.1); }
    .btn-guardar {
        margin-top: 5px; padding: 6px 12px; background: #3498db;
        color: white; border: none; border-radius: 4px; cursor: pointer; font-weight: bold;
        margin-right: 5px;
    }
    .btn-guardar:hover { background: #2980b9; }
    .btn-cancelar {
        margin-top: 5px; padding: 6px 12px; background: #95a5a6;
        color: white; border: none; border-radius: 4px; cursor: pointer; font-weight: bold;
    }
    .btn-cancelar:hover { background: #7f8c8d; }
    a {
        cursor: pointer;
        text-decoration: underline;
        color: #3498db;
    }
    a:hover {
        color: #2980b9;
    }
</style>
<script>
    // Textos traduïts (els injecta el servidor segons l'idioma de la interfície)
    const I18N_VISOR = TEXT_I18N_VISOR;

    // Escapar text per inserir-lo dins d'HTML
    function escHtml(s) {
        return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/\"/g, '&quot;');
    }

    // HTML de l'editor de notes (textarea + Guardar + Cancel·lar)
    function htmlEditorNota() {
        return '<textarea class=\"textarea-simple\" placeholder=\"' + escHtml(I18N_VISOR.nota_ph) + '\"></textarea>' +
               '<button class=\"btn-guardar\">' + escHtml(I18N_VISOR.btn_guardar) + '</button>' +
               '<button class=\"btn-cancelar\">' + escHtml(I18N_VISOR.btn_cancelar) + '</button>';
    }

    // Funció per obtenir el nom d'usuari actual dinàmicament
    function obtenirNomUsuari() {
        try {
            // Intentar llegir del camp de text de Shiny
            if (window.parent && window.parent.Shiny && window.parent.Shiny.inputBindings) {
                const nomInput = window.parent.document.getElementById('nom_usuari');
                if (nomInput && nomInput.value && nomInput.value.trim() !== '') {
                    return nomInput.value.trim();
                }
            }
        } catch(e) {
            // Si falla, usar el valor per defecte
        }
        // Fallback al valor inicial o Anònim
        return TEXT_NOM_USUARI || I18N_VISOR.anonim;
    }

    function indexarElements() {
        // Indexar: paràgrafs, títols, taules, gràfics i widgets DT (R)
        // Excloure tot el que viu DINS d'un widget DT (es genera dinàmicament i
        // desplaçaria els índexs). El comptador només avança amb elements vàlids.
        let comptador = 0;
        document.querySelectorAll('p, h1, h2, h3, h4, h5, h6, li, table, .plotly-graph-div, figure, .datatables.html-widget').forEach(function(el) {
            const dinsWidget = el.parentElement && el.parentElement.closest('.datatables.html-widget, .dataTables_wrapper');
            if (dinsWidget) return;
            el.setAttribute('data-element-idx', comptador++);
        });
        console.log('✅ Elements indexats:', comptador);
    }

    // Troba o crea el contenidor de notes d'un element.
    // Taules i widgets DT: germà immediat (data-for-idx). Resta: fill directe.
    function obtenirContenidor(element, idx) {
        const esTaulaOWidget = element.tagName === 'TABLE' || element.classList.contains('datatables');
        let contenidor = esTaulaOWidget
            ? element.parentNode.querySelector('.contenidor-notes[data-for-idx=\"' + idx + '\"]')
            : element.querySelector(':scope > .contenidor-notes');
        if (!contenidor) {
            contenidor = document.createElement('div');
            contenidor.classList.add('contenidor-notes');
            if (esTaulaOWidget) {
                contenidor.setAttribute('data-for-idx', idx);
                element.parentNode.insertBefore(contenidor, element.nextSibling);
            } else {
                element.appendChild(contenidor);
            }
        }
        return contenidor;
    }

    function carregarNotes() {
        const notesVelles = TEXT_JSON_NOTES;
        if(notesVelles && notesVelles.length > 0) {
            notesVelles.forEach(n => {
                if(n.element_idx !== undefined && n.text) {
                    dibuixarNotaAncorada(n.element_idx, n.text, n.id, n.usuari || I18N_VISOR.anonim);
                }
            });
        }
    }

    // Saltar a l'àncora si s'ha obert el capítol des d'un enllaç (resultats.html#sec-x)
    const ANCORA_INICIAL = TEXT_ANCORA;
    function anarAncora() {
        if (!ANCORA_INICIAL) return;
        const el = document.getElementById(ANCORA_INICIAL);
        if (el) el.scrollIntoView();
    }
    if (document.readyState === 'complete') {
        anarAncora();
    } else {
        window.addEventListener('load', anarAncora);
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', function() {
            indexarElements();
            carregarNotes();
            // Re-indexar després de 1 segon (per datatables que es generen dinàmicament)
            setTimeout(function() {
                console.log('🔄 Re-indexant (per datatables dinàmiques)...');
                indexarElements();
                carregarNotes();
            }, 1000);
        });
    } else {
        indexarElements();
        carregarNotes();
        // Re-indexar després de 1 segon (per datatables que es generen dinàmicament)
        setTimeout(function() {
            console.log('🔄 Re-indexant (per datatables dinàmiques)...');
            indexarElements();
            carregarNotes();
        }, 1000);
    }

    // Observer per detectar noves datatables que es generen
    const observer = new MutationObserver(function(mutations) {
        let haCanvis = false;
        mutations.forEach(function(mutation) {
            mutation.addedNodes.forEach(function(node) {
                if (node.nodeType === 1) { // Element node
                    if (node.classList && node.classList.contains('dataTables_wrapper')) {
                        haCanvis = true;
                    }
                }
            });
        });
        if (haCanvis) {
            console.log('🔄 Nova DataTable detectada, re-indexant...');
            setTimeout(function() {
                indexarElements();
            }, 500);
        }
    });

    observer.observe(document.body, {
        childList: true,
        subtree: true
    });

    document.addEventListener('click', function(e) {
        if (e.target.tagName === 'A' || e.target.closest('a')) {
            const link = e.target.tagName === 'A' ? e.target : e.target.closest('a');
            const href = link.getAttribute('href');

            if (href && href.startsWith('#')) {
                e.preventDefault();
                const targetId = href.substring(1);
                const targetElement = document.getElementById(targetId);
                if (targetElement) {
                    targetElement.scrollIntoView({ behavior: 'smooth' });
                }
                return;
            }

            if (href && (href.startsWith('http') || href.startsWith('www'))) {
                e.preventDefault();
                window.open(href, '_blank');
                return;
            }

            // Enllaç relatiu a un altre capítol (p. ex. resultats.html#sec-x):
            // l'obre l'app, si aquest capítol s'ha pujat
            if (href && !/^[a-z][a-z0-9+.-]*:/i.test(href) && !href.startsWith('//')) {
                const parts = href.split('#');
                const fitxer = decodeURIComponent(parts[0].split('?')[0].split('/').pop());
                if (/\\.html?$/i.test(fitxer)) {
                    e.preventDefault();
                    if (window.parent && window.parent.Shiny) {
                        window.parent.Shiny.setInputValue('obrir_document', {
                            nom: fitxer,
                            ancora: parts[1] ? decodeURIComponent(parts[1]) : '',
                            _timestamp: Date.now()
                        });
                    }
                    return;
                }
            }
        }

        if (e.target.closest('.contenidor-notes') || e.target.closest('.nota-flotant-hyp')) return;

        // FIX DATATABLES R (DT): Si cliquem dins d'un widget de datatables, usar el widget
        const datatableWidget = e.target.closest('.datatables.html-widget');
        if (datatableWidget) {
            console.log('🔍 Clic dins de widget datatables R (DT)');
            const idx = parseInt(datatableWidget.getAttribute('data-element-idx'));
            if (!isNaN(idx)) {
                console.log('✅ Usant widget datatables, idx:', idx);
                // Usar el widget com a element
                let element = datatableWidget;

                const contenidor = obtenirContenidor(element, idx);

                if (contenidor.querySelector('.textarea-simple')) return;

                const editorDiv = document.createElement('div');
                editorDiv.innerHTML = htmlEditorNota();
                contenidor.appendChild(editorDiv);

                const textarea = editorDiv.querySelector('.textarea-simple');
                const btnGuardar = editorDiv.querySelector('.btn-guardar');
                const btnCancelar = editorDiv.querySelector('.btn-cancelar');

                textarea.focus();

                btnGuardar.addEventListener('click', function() {
                    console.log('🔘 BTN GUARDAR CLICAT (datatables widget)');
                    const text = textarea.value.trim();
                    console.log('   Text:', text.substring(0, 50));
                    console.log('   idx:', idx);

                    if (text === '') {
                        console.warn('⚠️ Text buit');
                        editorDiv.remove();
                        if (contenidor.children.length === 0) contenidor.remove();
                        return;
                    }

                    const temporalId = 'temp_' + Date.now();
                    const nomUsuari = obtenirNomUsuari();
                    console.log('💾 Guardant...');
                    console.log('   ID temporal:', temporalId);
                    console.log('   Usuari:', nomUsuari);

                    dibuixarNotaAncorada(idx, text, temporalId, nomUsuari);
                    contenidor.removeChild(editorDiv);

                    if (window.parent && window.parent.Shiny) {
                        console.log('📡 Enviant a Shiny (guardar_anotacio)...');
                        window.parent.Shiny.setInputValue('guardar_anotacio', {
                            id: temporalId,
                            text: text,
                            element_idx: idx,
                            _timestamp: Date.now()
                        });
                        console.log('✅ Enviat!');
                    } else {
                        console.error('❌ window.parent.Shiny no disponible');
                    }
                });

                btnCancelar.addEventListener('click', function() {
                    editorDiv.remove();
                    if (contenidor.children.length === 0) contenidor.remove();
                });

                return; // Sortir aquí, ja hem gestionat el clic
            }
        }

        // Buscar element clickable (taules senceres, NO cel·les individuals)
        let element = e.target.closest('p, h1, h2, h3, h4, h5, h6, li, table, .plotly-graph-div, figure');

        if (!element) {
            console.log('⚠️ Element no clickable');
            return;
        }

        const idx = parseInt(element.getAttribute('data-element-idx'));
        console.log('✅ CLIC:', element.tagName, 'idx:', idx);

        if (isNaN(idx)) {
            console.error('❌ idx no vàlid!');
            return;
        }

        const contenidor = obtenirContenidor(element, idx);

        if (contenidor.querySelector('.textarea-simple')) return;

        const editorDiv = document.createElement('div');
        editorDiv.innerHTML = htmlEditorNota();
        contenidor.appendChild(editorDiv);

        const txtArea = editorDiv.querySelector('.textarea-simple');
        txtArea.focus();

        editorDiv.querySelector('.btn-guardar').addEventListener('click', function() {
            console.log('🔘 BTN GUARDAR CLICAT!');
            const text = txtArea.value.trim();
            console.log('   Text a guardar:', text.substring(0, 50) + '...');
            console.log('   Longitud:', text.length);
            console.log('   Element idx:', idx);

            if (text === '') {
                console.warn('⚠️ Text buit, no guardant');
                editorDiv.remove();
                if (contenidor.children.length === 0) contenidor.remove();
                return;
            }

            const temporalId = 'temp_' + Date.now();
            const nomUsuari = obtenirNomUsuari();
            console.log('💾 Guardant:', text.substring(0, 30) + '...');
            console.log('   ID temporal:', temporalId);
            console.log('   Usuari:', nomUsuari);

            dibuixarNotaAncorada(idx, text, temporalId, nomUsuari);
            editorDiv.remove();

            if (window.parent && window.parent.Shiny) {
                console.log('📡 Enviant a Shiny...');
                window.parent.Shiny.setInputValue('guardar_anotacio', {
                    id: temporalId,
                    text: text,
                    element_idx: idx,
                    _timestamp: Date.now()
                });
                console.log('✅ Event enviat a Shiny!');
            } else {
                console.error('❌ window.parent.Shiny no disponible!');
            }
        });

        editorDiv.querySelector('.btn-cancelar').addEventListener('click', function() {
            editorDiv.remove();
            if (contenidor.children.length === 0) contenidor.remove();
        });
    });

    function dibuixarNotaAncorada(elementIdx, text, id, usuari) {
        const element = document.querySelector('[data-element-idx=\"' + elementIdx + '\"]');
        if (!element) {
            console.error('❌ Element no trobat per idx:', elementIdx);
            return;
        }

        console.log('✅ Dibuixant nota:', element.tagName || element.className, 'idx:', elementIdx);

        // Evitar duplicats (carregarNotes es pot executar més d'un cop)
        if (id && document.querySelector('.nota-flotant-hyp[data-id=\"' + id + '\"]')) return;

        const contenidor = obtenirContenidor(element, elementIdx);

        const nota = document.createElement('div');
        nota.classList.add('nota-flotant-hyp');

        if (usuari) {
            const usuariSpan = document.createElement('span');
            usuariSpan.classList.add('nota-usuari');
            usuariSpan.textContent = '👤 ' + usuari;
            nota.appendChild(usuariSpan);
        }

        const textNode = document.createTextNode(text);
        nota.appendChild(textNode);

        nota.setAttribute('data-id', id);
        nota.title = I18N_VISOR.nota_esborrar;

        nota.addEventListener('dblclick', function(e) {
            e.stopPropagation();
            const notaId = this.getAttribute('data-id');
            this.remove();

            if (contenidor.children.length === 0) contenidor.remove();

            if (window.parent && window.parent.Shiny) {
                window.parent.Shiny.setInputValue('id_a_esborrar', {
                    id: notaId,
                    _timestamp: Date.now()
                });
            }
        });

        contenidor.appendChild(nota);
    }
</script>
"

# JavaScript per exportacions estàtiques
JS_EXPORTACIO_ESTATIC <- "
<style>
    p, h1, h2, h3, h4, h5, h6, li, table, .plotly-graph-div, figure { position: relative; padding: 5px; margin: 8px 0; }
    /* Estils específics per taules */
    table {
        border-collapse: collapse;
        margin: 10px 0;
    }
    /* Estil per comentaris de taules - just després de la taula */
    table + .contenidor-notes {
        display: block !important;
        position: static !important;
        margin: 0 0 20px 0 !important;
        padding: 15px 20px;
        background: linear-gradient(to right, #f0fdf4 0%, #ffffff 100%);
        border-left: 4px solid #10b981;
        border-radius: 0 8px 8px 0;
        box-shadow: 0 2px 8px rgba(0,0,0,0.08);
        transform: none !important;
        left: auto !important;
        top: auto !important;
        z-index: auto !important;
        max-width: 100% !important;
        min-width: 0 !important;
    }
    table + .contenidor-notes .nota-flotant-hyp {
        background: white;
        padding: 12px 16px;
        border-radius: 6px;
        border: 1px solid #d1fae5;
        margin: 8px 0;
    }
    /* Estils específics per gràfics */
    .plotly-graph-div .contenidor-notes, figure .contenidor-notes {
        position: relative;
        z-index: 100;
        background: rgba(255, 255, 255, 0.95);
        margin-top: 10px;
        padding: 10px;
        border-radius: 8px;
        box-shadow: 0 2px 8px rgba(0,0,0,0.15);
    }
    .contenidor-notes {
        display: block; margin-top: 8px; padding-left: 12px;
        border-left: 3px solid #27ae60; background: #f0fdf4;
    }
    .nota-flotant-hyp {
        border: 1px solid #d1fae5; border-radius: 6px;
        padding: 8px 12px; background: #ffffff; margin: 5px 0;
        box-shadow: 0 2px 4px rgba(0,0,0,0.06); color: #2c3e50;
        font-size: 13px; font-family: sans-serif; display: block;
    }
    .nota-usuari {
        font-size: 11px; color: #27ae60; font-weight: 600;
        font-style: italic; margin-bottom: 4px; display: block;
    }
    a {
        cursor: pointer;
        text-decoration: underline;
        color: #3498db;
    }
    a:hover {
        color: #2980b9;
    }
</style>
<script>
    document.addEventListener('click', function(e) {
        if (e.target.tagName === 'A' || e.target.closest('a')) {
            const link = e.target.tagName === 'A' ? e.target : e.target.closest('a');
            const href = link.getAttribute('href');

            if (href && href.startsWith('#')) {
                e.preventDefault();
                const targetId = href.substring(1);
                const targetElement = document.getElementById(targetId);
                if (targetElement) {
                    targetElement.scrollIntoView({ behavior: 'smooth' });
                }
                return;
            }

            if (href && (href.startsWith('http') || href.startsWith('www'))) {
                e.preventDefault();
                window.open(href, '_blank');
                return;
            }
        }
    });

    function inicialitzar() {
        // INDEXACIÓ IDÈNTICA a l'app (mateix selector i mateixes exclusions)
        let comptador = 0;
        document.querySelectorAll('p, h1, h2, h3, h4, h5, h6, li, table, .plotly-graph-div, figure, .datatables.html-widget').forEach(function(el) {
            const dinsWidget = el.parentElement && el.parentElement.closest('.datatables.html-widget, .dataTables_wrapper');
            if (dinsWidget) return;
            el.setAttribute('data-element-idx', comptador++);
        });

        const notes = TEXT_JSON_NOTES;
        if(notes && notes.length > 0) {
            notes.forEach(n => {
                if(n.element_idx !== undefined && n.text) {
                    const element = document.querySelector('[data-element-idx=\"' + n.element_idx + '\"]');
                    if (!element) return;

                    const esTaulaOWidget = element.tagName === 'TABLE' || element.classList.contains('datatables');
                    let contenidor = esTaulaOWidget
                        ? element.parentNode.querySelector('.contenidor-notes[data-for-idx=\"' + n.element_idx + '\"]')
                        : element.querySelector(':scope > .contenidor-notes');
                    if (!contenidor) {
                        contenidor = document.createElement('div');
                        contenidor.classList.add('contenidor-notes');
                        if (esTaulaOWidget) {
                            contenidor.setAttribute('data-for-idx', n.element_idx);
                            element.parentNode.insertBefore(contenidor, element.nextSibling);
                        } else {
                            element.appendChild(contenidor);
                        }
                    }

                    const nota = document.createElement('div');
                    nota.classList.add('nota-flotant-hyp');

                    if (n.usuari) {
                        const usuariSpan = document.createElement('span');
                        usuariSpan.classList.add('nota-usuari');
                        usuariSpan.textContent = '👤 ' + n.usuari;
                        nota.appendChild(usuariSpan);
                    }

                    const textNode = document.createTextNode(n.text);
                    nota.appendChild(textNode);

                    contenidor.appendChild(nota);
                }
            });
        }
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', inicialitzar);
    } else {
        inicialitzar();
    }
</script>
"

# Pàgina en l'idioma triat (idioma: ca, es, en)
ui_pagina <- function(idioma) {
  # Traduir amb l'idioma de la pàgina
  tx <- function(clau, ...) tr(clau, idioma, ...)

  dashboardPage(
  header = dashboardHeader(
    title = tags$div(
      style = "display: flex; align-items: center; gap: 12px;",
      tags$img(
        src = "comenta_logo.png",
        height = "60px",
        style = "vertical-align: middle; background: white; padding: 0px; border-radius: 55px; box-shadow: 0 0px 0px rgba(0,0,0,0.15);"
      ),
      tags$div(
        style = "display: inline-block;",
        tags$div(
          style = "font-size: 32px; font-weight: 700; letter-spacing: 0.8px; color: white; font-family: 'Poppins', sans-serif; line-height: 1;",
          "Comenta"
        ),
        tags$div(
          style = "font-size: 9px; font-weight: 400; letter-spacing: 1.5px; color: rgba(255,255,255,0.85); text-transform: uppercase;",
          tx("subtitol")
        )
      )
    )
  ),
  sidebar = dashboardSidebar(
    tags$div(style = "padding: 20px 15px;",
      selector_idioma(idioma),
      tags$div(
        style = "background: rgba(255, 193, 7, 0.15); padding: 12px; border-radius: 6px; border-left: 4px solid #ffc107; margin-bottom: 15px;",
        tags$div(style = "color: white; font-size: 12px; font-weight: 600; margin-bottom: 6px;", tx("avis_titol")),
        tags$div(style = "color: rgba(255,255,255,0.9); font-size: 10px; line-height: 1.4;",
          tx("avis_text")
        )
      ),
      textInput("nom_usuari", tx("nom_usuari")),
      hr(),
      tags$div(style = "margin-bottom: 10px;",
        tags$label(style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 5px; display: block;", tx("puja_doc")),
        # Es poden pujar diversos fitxers alhora (p. ex. capítols d'un Quarto book)
        fileInput("pujar_html", NULL, accept = c("text/html", ".html", "application/pdf", ".pdf"),
                  multiple = TRUE,
                  buttonLabel = tx("puja_boto"),
                  placeholder = tx("puja_cap"))
      ),
      # Cerca en tots els documents carregats
      ui_cerca(tx),
      tags$div(style = "margin: 20px 0; border-top: 2px solid rgba(255,255,255,0.3);"),

      # === Secció IA ===
      tags$div(
        style = "background: rgba(156, 39, 176, 0.2); padding: 12px; border-radius: 8px; margin-bottom: 15px; border-left: 4px solid #9c27b0;",
        tags$div(
          style = "display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px;",
          tags$label(style = "color: white; font-weight: 600; font-size: 13px; margin: 0;", tx("ia_titol")),
          actionButton("toggle_ia_config_pub", "⚙️", class = "btn-xs",
                      style = "background: rgba(255,255,255,0.3); border: none; color: white; padding: 4px 8px; border-radius: 4px;")
        ),
        conditionalPanel(
          condition = "input.toggle_ia_config_pub % 2 == 1",
          selectInput("ia_model_pub", tx("ia_model"),
                     choices = setNames(c("", "gemini", "ollama"),
                                        c(tx("ia_selecciona"), "Gemini Flash (Google)", "Ollama Local")),
                     selectize = FALSE),
          conditionalPanel(
            condition = "input.ia_model_pub == 'ollama'",
            uiOutput("ollama_model_selector_pub")
          ),
          conditionalPanel(
            condition = "input.ia_model_pub == 'gemini'",
            # Models gratuïts; "Automàtic" prova'ls per ordre si un està saturat
            selectInput("gemini_model_pub", tx("ia_model_gemini"),
                       choices = c(setNames(list("auto"), tx("ia_automatic")), GEMINI_MODELS_GRATUITS),
                       selected = "auto",
                       selectize = FALSE),
            textInput("gemini_api_key_pub", "API Key:",
                     placeholder = "AIzaSy...",
                     value = ""),
            tags$a(href = "https://makersuite.google.com/app/apikey", target = "_blank",
                  style = "color: white; font-size: 9px; text-decoration: underline;",
                  tx("ia_obtenir_key"))
          ),
          # Per defecte, la IA respon en l'idioma de la interfície
          selectInput("ia_idioma_pub", tx("ia_idioma"),
                     choices = c("Català" = "catala", "Español" = "espanyol", "English" = "angles"),
                     selected = IDIOMA_IA[[idioma]],
                     selectize = FALSE),
          numericInput(
            "ia_max_paraules",
            tx("ia_max_paraules"),
            value = 200, 
            min = 1, 
            max = 1000),
          uiOutput("ia_status_text_pub")
        ),
        # Avís de privacitat segons el model
        conditionalPanel(
          condition = "input.ia_model_pub == 'gemini'",
          tags$div(
            style = "color: #ffc107; font-size: 9px; margin-bottom: 6px;",
            tx("ia_avis_gemini")
          )
        ),
        textAreaInput("text_resumir_pub", tx("ia_text"),
                     placeholder = tx("ia_text_ph"),
                     rows = 3),
        textAreaInput("ia_instruccio_pub", tx("ia_instruccio"),
                     placeholder = tx("ia_instruccio_ph"),
                     rows = 3),
        # Plantilles: només omplen el camp d'instrucció (editable)
        tags$div(style = "display: flex; flex-wrap: wrap; gap: 4px; margin-bottom: 5px;",
                 box(
                   background = "info", 
                   width = 12, 
                   title = tx("ia_prompts"),
                   div(
                     style = "display: flex; flex-wrap: wrap; gap: 10px 14px; align-items: center;",
                     actionLink("plantilla_consulta", tx("pl_consulta"), style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_resumir", tx("pl_resumir"), style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_interpretar", tx("pl_interpretar"), style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_analitzar", tx("pl_analitzar"), style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_recomanar", tx("pl_recomanar"), style = "color: white; font-size: 11px; white-space: nowrap;")
                   )
                 )
        ),
        checkboxInput("ia_anotar_pub", tx("ia_anotar"), value = TRUE),
        tags$div(style = "display: flex; gap: 5px; margin-top: 5px;",
          actionButton("executar_ia_pub", tx("ia_executar"),
                      class = "btn-success btn-sm",
                      style = "width: 100%; font-weight: 600; font-size: 11px;"),
          actionButton("traduir_ia_pub", tx("ia_traduir"),
                      class = "btn-info btn-sm",
                      style = "width: 100%; font-weight: 600; font-size: 11px;")),
        tags$div(id = "resum_resultat_pub",
                style = "margin-top: 10px; padding: 8px; background: rgba(255,255,255,0.95); border-radius: 6px; display: none; color: #2c3e50; font-size: 11px;")
      ),

      tags$div(style = "margin: 20px 0; border-top: 2px solid rgba(255,255,255,0.3);"),
      tags$label(style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 10px; display: block;", tx("descarregar_titol")),
      downloadButton("descarregar_html", tx("descarregar_boto"),
                    icon = icon("download"),
                    class = "btn-success",
                    style = "width: 100%; margin: 0;"),
      br(), br(),
      textOutput("avis"),
      tags$div(
        style = "color: rgba(255,255,255,0.7); font-size: 9px; margin-top: 15px;",
        tx("privacitat_us"),
        tags$br(),
        tags$a(href = "https://db-ip.com", target = "_blank",
               style = "color: rgba(255,255,255,0.7);", "IP Geolocation by DB-IP")
      )
    ),
    width = "350px"
  ),
  body = dashboardBody(
    tags$head(
      tags$style(HTML("
        @import url('https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&display=swap');

        body, .sidebar, .main-header {
          font-family: 'Poppins', -apple-system, BlinkMacSystemFont, sans-serif !important;
        }

        .main-sidebar {
          background: linear-gradient(180deg, #17a2b8 0%, #138496 100%) !important;
          box-shadow: 2px 0 10px rgba(0,0,0,0.1);
        }

        .sidebar label {
          color: #ffffff !important;
          font-weight: 500;
          font-size: 13px;
        }

        .sidebar .form-control,
        .sidebar .selectize-input {
          background-color: #ffffff;
          color: #2c3e50;
          border-radius: 8px;
          border: none;
          box-shadow: 0 2px 4px rgba(0,0,0,0.1);
        }

        .sidebar .btn-success {
          background: #ffffff !important;
          color: #28a745 !important;
          border: none;
          font-weight: 600;
          border-radius: 8px;
          padding: 10px 20px;
        }

        .sidebar .btn-success:hover {
          background: #f8f9fa !important;
          transform: translateY(-2px);
          box-shadow: 0 4px 8px rgba(0,0,0,0.15);
        }

        #avis {
          color: #ffffff;
          background: rgba(255, 255, 255, 0.15);
          padding: 10px;
          border-radius: 8px;
          font-size: 11px;
          text-align: center;
        }

        .main-header {
          background: linear-gradient(135deg, #17a2b8 0%, #138496 100%) !important;
          box-shadow: 0 2px 10px rgba(23, 162, 184, 0.2);
        }

        .content-wrapper {
          background-color: #f5f6fa;
        }

        iframe {
          border: 1px solid #e9ecef !important;
          border-radius: 8px !important;
          box-shadow: 0 2px 12px rgba(0, 0, 0, 0.06) !important;
        }
      "))
    ),
    useShinyjs(),

    # Idioma i diccionari per al JS (abans d'auto_interpret.js, que el fa servir)
    tags$head(
      script_idioma(idioma),
      tags$script(src = "auto_interpret.js"),
      script_cerca()
    ),

    box(
      width = 12,
      status = NULL,
      solidHeader = FALSE,
      collapsible = FALSE,
      uiOutput("selector_documents"),
      uiOutput("resultats_cerca"),
      uiOutput("visor")
    ),
    tags$div(
      style = "position: fixed; bottom: 0; left: 0; right: 0; background: rgba(255,255,255,0.95); padding: 10px; text-align: center; font-size: 11px; color: #666; border-top: 1px solid #dee2e6; z-index: 1000; backdrop-filter: blur(5px);",
      HTML('Comenta v1.0.0 | <a href="https://github.com/idisba/comenta" target="_blank" style="color: #007bff;">GitHub</a> | MIT License | IDISBA Bioinformàtica')
    )
  )
  )
}

server <- function(input, output, session) {

  # Idioma de la interfície (l'envia script_idioma() en connectar-se)
  idioma <- reactive(idioma_valid(input$idioma_ui))
  # Traduir amb l'idioma de la sessió
  tx <- function(clau, ...) tr(clau, idioma(), ...)
  # Nom d'usuari o "Anònim" en l'idioma actual
  nom_o_anonim <- function(nom) {
    if (!is.null(nom) && trimws(nom) != "") trimws(nom) else tx("anonim")
  }

  # Límit de paraules per a les respostes IA (valor per defecte si està buit o és invàlid)
  max_par <- function() {
    v <- input$ia_max_paraules
    if (is.null(v) || is.na(v) || v < 1) 200L else as.integer(v)
  }
  # Crear directori temporal per PDFs de sessió
  dir_temp_session <- file.path("www", "temp", session$token)
  if (!dir.exists(dir_temp_session)) {
    dir.create(dir_temp_session, recursive = TRUE)
  }

  # Registre d'ús anònim: sessió aleatòria, origen intern/extern, visitant
  # pseudònim diari i dispositiu. No es desa la IP ni cap contingut.
  id_sessio <- substr(session$token, 1, 8)
  observeEvent(input$registre_info, {
    registrar_inici_sessio(session, info = input$registre_info)
  }, once = TRUE)
  inici_sessio <- Sys.time()

  # Netejar al tancar sessió
  session$onSessionEnded(function() {
    registrar_us(id_sessio, "fi", round(as.numeric(difftime(Sys.time(), inici_sessio, units = "mins")), 1))
    if (dir.exists(dir_temp_session)) {
      unlink(dir_temp_session, recursive = TRUE)
    }
  })

  # Variables reactives de sessió (només en memòria)
  # Documents carregats (p. ex. capítols d'un Quarto book), per nom de fitxer:
  #   list(tipus = "html"/"pdf", html = text HTML, pdf_path = ruta temporal)
  documents <- reactiveVal(list())
  doc_actiu <- reactiveVal(NULL)  # nom del document visible
  # Comptador de pujades: força el re-render del visor encara que es torni a
  # pujar un fitxer amb el mateix nom
  versio_document <- reactiveVal(0)
  # Àncora (#id) on saltar en obrir un capítol des d'un enllaç
  ancora_pendent <- reactiveVal(NULL)

  # Document visible (o NULL)
  doc_actual <- function() {
    nom <- doc_actiu()
    if (is.null(nom)) NULL else documents()[[nom]]
  }

  # Cada anotació porta el nom del document on s'ha fet
  anotacions <- reactiveVal(data.frame(
    id = character(),
    text = character(),
    element_idx = integer(),
    usuari = character(),
    tipus = character(),
    pagina = integer(),
    x = numeric(),
    y = numeric(),
    document = character(),
    stringsAsFactors = FALSE
  ))

  # Anotacions d'un document
  notes_document <- function(nom) {
    notes <- anotacions()
    notes[notes$document == nom, , drop = FALSE]
  }

  status <- reactiveVal("")

  # === Secció IA ===

  # Selector de models Ollama
  output$ollama_model_selector_pub <- renderUI({
    if (ia_ollama_disponible) {
      models <- ollama_llistar_models()

      if (length(models) > 0) {
        model_recomanat <- ollama_model_recomanat()

        selectInput("ollama_model_pub", tx("ia_model_ollama"),
                   choices = setNames(models, models),
                   selected = model_recomanat,
                   selectize = FALSE)
      } else {
        tags$div(
          style = "color: rgba(255,255,255,0.9); font-size: 10px; padding: 5px;",
          tx("ia_sense_models")
        )
      }
    } else {
      tags$div(
        style = "color: rgba(255,255,255,0.9); font-size: 10px; padding: 5px;",
        tx("ia_ollama_no")
      )
    }
  })

  # Estat de configuració IA
  output$ia_status_text_pub <- renderUI({
    model <- input$ia_model_pub

    if (is.null(model) || model == "") {
      return(tags$div(
        style = "color: rgba(255,255,255,0.85); font-size: 9px; margin-top: 8px;",
        tx("ia_sel_model")
      ))
    }

    if (model == "gemini") {
      api_key <- input$gemini_api_key_pub

      if (is.null(api_key) || api_key == "") {
        return(tags$div(
          style = "color: #ffc107; font-size: 9px; margin-top: 8px;",
          tx("ia_falta_key")
        ))
      } else {
        return(tags$div(
          style = "color: #4caf50; font-size: 9px; margin-top: 8px;",
          tx("ia_gemini_ok")
        ))
      }
    } else if (model == "ollama") {
      if (ia_ollama_disponible) {
        return(tags$div(
          style = "color: #4caf50; font-size: 9px; margin-top: 8px;",
          tx("ia_ollama_ok")
        ))
      } else {
        return(tags$div(
          style = "color: #ffc107; font-size: 9px; margin-top: 8px;",
          tx("ia_ollama_no")
        ))
      }
    }
  })

  # --- Helpers IA ---
  # Valida el model triat i prepara la clau. Retorna proveïdor, model i nom
  config_ia <- function() {
    proveidor <- input$ia_model_pub
    if (is.null(proveidor) || proveidor == "") {
      stop(tx("err_sel_model"))
    }
    if (proveidor == "gemini") {
      api_key <- input$gemini_api_key_pub
      if (is.null(api_key) || api_key == "") stop(tx("err_falta_key"))
      Sys.setenv(GEMINI_API_KEY = api_key)
      return(list(proveidor = "gemini", model = input$gemini_model_pub %||% "auto", nom = "Gemini"))
    }
    if (!ia_ollama_disponible) stop(tx("err_ollama_no"))
    model <- input$ollama_model_pub
    if (is.null(model) || model == "") stop(tx("err_sel_ollama"))
    list(proveidor = "ollama", model = model, nom = model)
  }

  # Notificar quin model ha respost; avisar si no és el que s'havia triat
  # accio: consulta, analisi, traduccio, element:<accio>
  notificar_model <- function(cfg, resultat, accio = "") {
    usat <- attr(resultat, "model") %||% cfg$nom
    registrar_us(id_sessio, "ia", paste0(accio, " | ", cfg$proveidor, ":", usat))
    triat <- cfg$model %||% "auto"
    if (cfg$proveidor == "gemini" && triat != "auto" && triat != usat) {
      showNotification(
        tx("model_substitut", triat = triat, usat = usat),
        type = "warning", duration = 6
      )
    } else {
      showNotification(tx("fet_amb", model = usat), type = "message", duration = 4)
    }
  }

  # Capçalera de les anotacions generades amb IA (indica el model que ha respost)
  capcalera_ia <- function(resultat) {
    paste0(tx("capcalera_ia", model = attr(resultat, "model") %||% tx("model_desconegut")), "\n")
  }

  # Convertir un valor R en literal JS segur (cometes, salts de línia...)
  js_str <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE))

  # Text de resposta -> HTML segur
  a_html <- function(x) gsub("\n", "<br>", htmltools::htmlEscape(x))

  # Mostrar resultat al requadre de la barra lateral
  mostrar_resultat_ia <- function(titol, resultat) {
    runjs(sprintf(
      "$('#resum_resultat_pub').html('<strong>' + %s + '</strong><br><br>' + %s).show();",
      js_str(titol), js_str(a_html(resultat))
    ))
  }

  # Afegir el resultat com a anotació a l'element del document que conté el text
  anotar_resultat_ia <- function(text_origen, resultat) {
    paraules <- strsplit(gsub("\\s+", " ", trimws(text_origen)), " ")[[1]]
    text_buscar <- paste(head(paraules, 8), collapse = " ")
    runjs(sprintf("(function() {
      try {
        var iframe = document.querySelector('iframe');
        if (!iframe || !iframe.contentWindow) return;
        var doc = iframe.contentDocument || iframe.contentWindow.document;
        var textBuscar = %s;
        var resum = %s;
        var nomUsuari = $('#nom_usuari').val() || 'IA';
        // Element indexat més intern que conté el text
        var elements = Array.from(doc.querySelectorAll('[data-element-idx]')).reverse();
        var elementTrobat = elements.find(function(el) {
          return (el.textContent || '').replace(/\\s+/g, ' ').trim().indexOf(textBuscar) !== -1;
        });
        if (!elementTrobat) {
          Shiny.setInputValue('ia_anotacio_error', {
            error: %s, _timestamp: Date.now()
          });
          return;
        }
        var idx = parseInt(elementTrobat.getAttribute('data-element-idx'));
        var temporalId = 'ia_' + Date.now();
        iframe.contentWindow.dibuixarNotaAncorada(idx, resum, temporalId, nomUsuari + ' (IA)');
        elementTrobat.scrollIntoView({ behavior: 'smooth', block: 'center' });
        Shiny.setInputValue('guardar_anotacio', {
          id: temporalId, text: resum, element_idx: idx, _timestamp: Date.now()
        });
      } catch (e) {
        console.error('Error afegint anotació IA:', e);
      }
    })();", js_str(text_buscar), js_str(resultat), js_str(tx("text_no_trobat"))))
  }

  # Executar una crida IA amb barra de progrés, resultat i anotació opcional
  # text_obligatori: FALSE per a consultes (n'hi ha prou amb la instrucció)
  # anotar: FALSE quan el text no prové del document (consulta)
  executar_ia <- function(missatge, titol, crida, text_obligatori = TRUE, anotar = TRUE, accio = "") {
    text <- trimws(input$text_resumir_pub %||% "")
    if (text_obligatori && nchar(text) < 2) {
      showNotification(tx("avis_escriu_text"), type = "warning", duration = 3)
      return(invisible())
    }
    withProgress(message = missatge, value = 0.3, {
      tryCatch({
        cfg <- config_ia()
        resultat <- crida(text, cfg)
        incProgress(0.6)
        mostrar_resultat_ia(titol, resultat)
        if (anotar && isTRUE(input$ia_anotar_pub) && text != "") anotar_resultat_ia(text, paste0(capcalera_ia(resultat), resultat))
        notificar_model(cfg, resultat, accio)
      }, error = function(e) {
        registrar_us(id_sessio, "error_ia", paste0(accio, " | ", conditionMessage(e)))
        showNotification(
          HTML(paste0("<strong>", tx("err_ia"), "</strong><br>", gsub("\n", "<br>", htmltools::htmlEscape(conditionMessage(e))))),
          type = "error", duration = 10
        )
      })
    })
  }

  # Plantilles: omplen el camp d'instrucció (l'usuari la pot editar)
  lapply(names(PLANTILLES_IA), function(nom) {
    observeEvent(input[[paste0("plantilla_", nom)]], {
      updateTextAreaInput(session, "ia_instruccio_pub", value = plantilles_ia(idioma())[[nom]])
    })
  })

  # Executar instrucció lliure
  # Executar: amb text + instrucció analitza el text; amb només un dels dos
  # camps (o la plantilla Consulta) fa una consulta lliure a la IA
  observeEvent(input$executar_ia_pub, {
    instruccio <- trimws(input$ia_instruccio_pub %||% "")
    text <- trimws(input$text_resumir_pub %||% "")
    if (instruccio == "" && text == "") {
      showNotification(tx("avis_escriu_cons"), type = "warning", duration = 3)
      return()
    }
    consulta <- es_consulta(text, instruccio)
    executar_ia(
      if (consulta) tx("prog_consulta") else tx("prog_analisi"),
      if (consulta) tx("titol_consulta") else tx("titol_resposta"),
      function(text, cfg) {
        consulta_ia(text, instruccio, cfg$proveidor, cfg$model,
                    idioma = input$ia_idioma_pub %||% "catala",
                    max_paraules = max_par())
      },
      text_obligatori = FALSE,
      anotar = !consulta,
      accio = if (consulta) "consulta" else "analisi"
    )
  })

  # Traduir (sense límit de paraules)
  observeEvent(input$traduir_ia_pub, {
    executar_ia(tx("prog_traduccio"), tx("titol_traduccio"), function(text, cfg) {
      traduir_ia(text, cfg$proveidor, cfg$model,
                 idioma_desti = input$ia_idioma_pub %||% "catala")
    }, accio = "traduccio")
  })

  # Gestió d'errors de l'anotació automàtica
  observeEvent(input$ia_anotacio_error, {
    req(input$ia_anotacio_error$error)

    showNotification(
      HTML(paste0(
        "<strong>", tx("anot_no_afegida"), "</strong><br>",
        htmltools::htmlEscape(input$ia_anotacio_error$error), "<br><br>",
        "<small>", tx("anot_manual"), "</small>"
      )),
      type = "warning",
      duration = 8
    )
  })


  # === Fi secció IA ===

  # Accions IA sobre elements del document (text, taules, gràfics, seccions)
  # accio: plantilla (resumir/interpretar/analitzar/recomanar), 'lliure' o 'traduir'
  observeEvent(input$auto_interpretar, {
    req(input$auto_interpretar)
    element <- input$auto_interpretar
    accio <- element$accio %||% "lliure"

    missatge <- switch(accio,
      interpretar = tx("prog_interpretar"),
      analitzar   = tx("prog_analitzar"),
      recomanar   = tx("prog_recomanar"),
      resumir     = tx("prog_resumir"),
      traduir     = tx("prog_traduccio"),
      tx("prog_consulta")
    )

    withProgress(message = missatge, value = 0.3, {
      tryCatch({
        cfg <- config_ia()
        idioma <- input$ia_idioma_pub %||% "catala"

        if (accio == "traduir") {
          resultat <- traduir_ia(element$dades, cfg$proveidor, cfg$model, idioma_desti = idioma)
        } else {
          # Instrucció: la lliure enviada des de l'element o la plantilla de l'acció
          instruccio <- if (accio == "lliure") element$instruccio else plantilles_ia(idioma())[[accio]]
          if (is.null(instruccio) || trimws(instruccio) == "") {
            stop(tx("err_falta_instr"))
          }
          # Indicar el tipus de contingut (taula, gràfic, secció...) al model
          contingut <- paste0("[Tipus de contingut: ", element$tipus_dades %||% "general", "]\n", element$dades)
          resultat <- consulta_ia(contingut, instruccio, cfg$proveidor, cfg$model,
                                  idioma = idioma, max_paraules = max_par())
        }

        incProgress(0.6)

        if (!is.null(resultat) && nchar(resultat) > 0) {
          runjs(sprintf(
            "mostrarResultatInterpretacio(%s, %s, %s, %s);",
            js_str(element$element_id), js_str(a_html(resultat)), js_str(accio),
            js_str(capcalera_ia(resultat))
          ))
          notificar_model(cfg, resultat, paste0("element:", accio))
        }

      }, error = function(e) {
        registrar_us(id_sessio, "error_ia", paste0("element:", accio, " | ", conditionMessage(e)))
        runjs(sprintf("amagarLoadingElement(%s);", js_str(element$element_id)))
        showNotification(
          HTML(paste0("<strong>", tx("err"), "</strong><br>", gsub("\n", "<br>", htmltools::htmlEscape(conditionMessage(e))))),
          type = "error", duration = 10
        )
      })
    })
  })

  # Fer accessible el directori www
  addResourcePath("www", normalizePath("www"))

  # Pujar documents (un o diversos: p. ex. els capítols d'un Quarto book)
  # Els documents nous s'afegeixen als que ja hi ha; si un nom ja existeix,
  # se substitueix i se n'esborren les anotacions (els índexs ja no casarien).
  observeEvent(input$pujar_html, {
    req(input$pujar_html)
    fitxers <- input$pujar_html

    tryCatch({
      docs <- documents()
      notes <- anotacions()

      for (i in seq_len(nrow(fitxers))) {
        nom <- basename(fitxers$name[i])
        extension <- tolower(tools::file_ext(nom))
        registrar_us(id_sessio, "document", extension)

        if (extension == "pdf") {
          # Guardar el PDF a la carpeta temporal de la sessió (el serveix el visor)
          pdf_temp <- file.path(dir_temp_session, nom)
          file.copy(fitxers$datapath[i], pdf_temp, overwrite = TRUE)
          docs[[nom]] <- list(tipus = "pdf", html = NULL, pdf_path = pdf_temp,
                              text_cerca = text_cerca_pdf(pdf_temp))
        } else {
          html_content <- paste(readLines(fitxers$datapath[i], warn = FALSE, encoding = "UTF-8"), collapse = "\n")
          docs[[nom]] <- list(tipus = "html", html = html_content, pdf_path = NULL,
                              text_cerca = text_cerca_html(html_content))
        }

        # Substitució: treure les anotacions antigues d'aquest document
        n_velles <- sum(notes$document == nom)
        if (n_velles > 0) {
          notes <- notes[notes$document != nom, , drop = FALSE]
          showNotification(tx("doc_substituit", nom = nom, n = n_velles), type = "warning", duration = 6)
        }
      }

      documents(docs)
      anotacions(notes)
      # Mostrar el primer dels fitxers pujats
      ancora_pendent(NULL)
      doc_actiu(basename(fitxers$name[1]))
      versio_document(versio_document() + 1)

      if (nrow(fitxers) > 1) {
        status(tx("status_n_docs", n = nrow(fitxers)))
      } else if (docs[[doc_actiu()]]$tipus == "pdf") {
        status(tx("status_pdf", nom = doc_actiu()))
      } else {
        status(tx("status_html", nom = doc_actiu()))
      }

    }, error = function(e) {
      status(tx("status_error", missatge = conditionMessage(e)))
    })
  })

  # --- Navegació entre documents ---

  # Selector de document (només quan n'hi ha més d'un)
  output$selector_documents <- renderUI({
    noms <- names(documents())
    actiu <- doc_actiu()
    if (length(noms) < 2 || is.null(actiu)) return(NULL)
    pos <- match(actiu, noms)

    tags$div(
      style = "display: flex; align-items: center; gap: 8px; margin-bottom: 10px;",
      tags$span(style = "font-weight: 600; color: #2c3e50; white-space: nowrap;", tx("doc_label")),
      actionButton("doc_anterior", "◀", class = "btn-sm", title = tx("doc_anterior"),
                   disabled = if (pos == 1) "disabled"),
      tags$div(
        style = "flex: 1; min-width: 200px;",
        selectInput("document_actiu", NULL, choices = noms, selected = actiu,
                    width = "100%", selectize = FALSE)
      ),
      actionButton("doc_seguent", "▶", class = "btn-sm", title = tx("doc_seguent"),
                   disabled = if (pos == length(noms)) "disabled"),
      tags$span(style = "color: #6c757d; font-size: 12px; white-space: nowrap;",
                tx("doc_comptador", pos = pos, total = length(noms)))
    )
  })

  # Canviar de document (selector o botons)
  canviar_document <- function(nom) {
    if (!is.null(nom) && nom %in% names(documents()) && !identical(nom, doc_actiu())) {
      doc_actiu(nom)
    }
  }
  observeEvent(input$document_actiu, {
    ancora_pendent(NULL)
    canviar_document(input$document_actiu)
  })
  observeEvent(input$doc_anterior, {
    noms <- names(documents())
    pos <- match(doc_actiu(), noms)
    if (!is.na(pos) && pos > 1) {
      ancora_pendent(NULL)
      canviar_document(noms[pos - 1])
    }
  })
  observeEvent(input$doc_seguent, {
    noms <- names(documents())
    pos <- match(doc_actiu(), noms)
    if (!is.na(pos) && pos < length(noms)) {
      ancora_pendent(NULL)
      canviar_document(noms[pos + 1])
    }
  })

  # Enllaç a un altre capítol des del document (p. ex. resultats.html#sec-x)
  observeEvent(input$obrir_document, {
    nom <- input$obrir_document$nom
    ancora <- input$obrir_document$ancora %||% ""
    req(nom)

    if (!nom %in% names(documents())) {
      showNotification(tx("capitol_no_carregat", nom = nom), type = "warning", duration = 6)
      return()
    }
    if (identical(nom, doc_actiu())) {
      # Mateix document: només saltar a l'àncora
      if (ancora != "") {
        runjs(sprintf(
          "(function() { var f = document.getElementById('iframe_document'); if (!f) return;
             var el = f.contentDocument.getElementById(%s); if (el) el.scrollIntoView({ behavior: 'smooth' }); })();",
          js_str(ancora)
        ))
      }
      return()
    }
    ancora_pendent(if (ancora != "") ancora else NULL)
    doc_actiu(nom)
  })

  # --- Cerca en tots els documents (R/cerca.R) ---
  servidor_cerca(
    input, output, session,
    textos = reactive(lapply(documents(), function(d) list(tipus = d$tipus, text = d$text_cerca))),
    doc_actiu = doc_actiu,
    obrir_doc = function(nom) {
      ancora_pendent(NULL)
      canviar_document(nom)
    },
    tx = tx,
    registrar = function(esdeveniment, detall) registrar_us(id_sessio, esdeveniment, detall)
  )

  # --- Generació d'HTML ---

  # Injectar un bloc JS/CSS abans de </body> (o al final si no n'hi ha)
  injectar_js <- function(html_base, js_injectable) {
    html_final <- sub("</body>", paste0(js_injectable, "</body>"), html_base, ignore.case = TRUE)
    if (html_base == html_final) html_final <- paste0(html_base, js_injectable)
    html_final
  }

  # HTML del visor per al document actiu (es genera en obrir-lo, no per cada anotació)
  generar_html_visor <- function() {
    doc <- doc_actual()
    req(doc, doc$tipus == "html")

    notes <- notes_document(doc_actiu())
    usuari <- nom_o_anonim(input$nom_usuari)

    js_notes <- jsonlite::toJSON(notes, auto_unbox = FALSE)
    js_usuari <- jsonlite::toJSON(usuari, auto_unbox = TRUE)
    js_ancora <- jsonlite::toJSON(ancora_pendent() %||% "", auto_unbox = TRUE)
    # Textos de l'editor de notes en l'idioma actual
    claus_visor <- c("nota_ph", "btn_guardar", "btn_cancelar", "nota_esborrar", "anonim")
    js_i18n <- jsonlite::toJSON(setNames(lapply(claus_visor, tx), claus_visor), auto_unbox = TRUE)

    js_injectable <- sub("TEXT_JSON_NOTES", js_notes, JS_VISOR_LIVE, fixed = TRUE)
    js_injectable <- sub("TEXT_NOM_USUARI", js_usuari, js_injectable, fixed = TRUE)
    js_injectable <- sub("TEXT_I18N_VISOR", js_i18n, js_injectable, fixed = TRUE)
    js_injectable <- sub("TEXT_ANCORA", js_ancora, js_injectable, fixed = TRUE)

    injectar_js(doc$html, js_injectable)
  }

  # HTML estàtic d'un document per a la descàrrega
  generar_html_estatic <- function(nom) {
    doc <- documents()[[nom]]
    js_notes <- jsonlite::toJSON(notes_document(nom), auto_unbox = FALSE)
    js_injectable <- sub("TEXT_JSON_NOTES", js_notes, JS_EXPORTACIO_ESTATIC, fixed = TRUE)
    injectar_js(doc$html, js_injectable)
  }

  # HTML autònom amb un PDF incrustat i les seves anotacions
  generar_pdf_autonom <- function(nom) {
    doc <- documents()[[nom]]

    tryCatch({
      # Llegir el template
      template_path <- "template_pdf_autonom.html"
      if (!file.exists(template_path)) {
        cat("❌ No es troba el template:", template_path, "\n")
        return("")
      }

      template <- paste(readLines(template_path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")

      pdf_data_uri <- paste0("data:application/pdf;base64,", base64enc::base64encode(doc$pdf_path))

      # Anotacions PDF del document
      notes_pdf <- notes_document(nom)
      notes_pdf <- notes_pdf[notes_pdf$tipus == "pdf", , drop = FALSE]

      # Substituir placeholders
      html_final <- template
      html_final <- gsub("{{TITLE}}", nom, html_final, fixed = TRUE)
      html_final <- gsub("{{NUM_ANNOTATIONS}}", nrow(notes_pdf), html_final, fixed = TRUE)
      html_final <- gsub("{{PDF_BASE64}}", pdf_data_uri, html_final, fixed = TRUE)
      html_final <- gsub("{{ANNOTATIONS_JSON}}",
                        jsonlite::toJSON(notes_pdf, auto_unbox = FALSE, dataframe = "rows"),
                        html_final, fixed = TRUE)

      return(html_final)
    }, error = function(e) {
      cat("❌ Error generant PDF autònom:", conditionMessage(e), "\n")
      return("")
    })
  }

  # Mostrar visor
  output$visor <- renderUI({
    # Només re-renderitzar quan canvia el document, NO quan canvien anotacions
    doc_actiu()
    versio_document()
    doc <- isolate(doc_actual())

    if (is.null(doc)) {
      # Missatge inicial (es torna a dibuixar quan arriba l'idioma de la sessió)
      return(tags$div(
        style="display: flex; flex-direction: column; justify-content: center; align-items: center; min-height: 100vh; padding: 20px; text-align: center;",
        tags$h3(style = "color: #95a5a6;", tx("visor_buit_titol")),
        tags$p(style = "color: #bdc3c7; font-size: 14px;",
               tx("visor_buit_text"))
      ))
    }

    nom <- isolate(doc_actiu())

    if (doc$tipus == "pdf") {
      # Visor PDF interactiu
      nom_usuari_actual <- isolate(nom_o_anonim(input$nom_usuari))

      # URL relativa al PDF temporal
      pdf_url <- paste0("temp/", session$token, "/", nom)

      tags$iframe(
        id = "pdf_viewer",
        `data-doc` = nom,
        src = paste0("www/pdf_viewer.html?file=", URLencode(pdf_url, reserved = TRUE),
                     "&doc=", URLencode(nom, reserved = TRUE),
                     "&user=", URLencode(nom_usuari_actual, reserved = TRUE),
                     "&lang=", isolate(idioma())),
        style = "width: 100%; height: calc(100vh - 180px); border: 1px solid #dee2e6; background: white;"
      )
    } else {
      # Mostrar visor HTML - usar isolate per no regenerar amb cada anotació
      html <- isolate(generar_html_visor())
      isolate(ancora_pendent(NULL))
      tags$iframe(
        id = "iframe_document",
        `data-doc` = nom,
        srcdoc = html,
        style = "width: 100%; height: calc(100vh - 180px); border: 1px solid #dee2e6; background: white;"
      )
    }
  })

  # Afegir una anotació al document actiu
  afegir_anotacio <- function(fila) {
    fila$document <- doc_actiu() %||% ""
    anotacions(rbind(anotacions(), fila))
  }

  # Guardar anotació HTML
  observeEvent(input$guardar_anotacio, {
    cat("📡 Event guardar_anotacio rebut!\n")

    dades <- input$guardar_anotacio
    registrar_us(id_sessio, "anotacio")
    cat("   ID:", dades$id, "\n")
    cat("   Text:", substr(dades$text, 1, 50), "...\n")
    cat("   Element idx:", dades$element_idx, "\n")

    req(dades$text)

    afegir_anotacio(data.frame(
      id = as.character(dades$id),
      text = as.character(dades$text),
      element_idx = as.integer(dades$element_idx),
      usuari = nom_o_anonim(input$nom_usuari),
      tipus = "html",
      pagina = NA_integer_,
      x = NA_real_,
      y = NA_real_,
      stringsAsFactors = FALSE
    ))
    cat("✅ Anotació guardada! Total anotacions:", nrow(anotacions()), "\n")
  })

  # Guardar anotació PDF
  observeEvent(input$guardar_anotacio_pdf, {
    dades <- input$guardar_anotacio_pdf
    req(dades$text)

    afegir_anotacio(data.frame(
      id = as.character(dades$id),
      text = as.character(dades$text),
      element_idx = NA_integer_,
      usuari = nom_o_anonim(input$nom_usuari),
      tipus = "pdf",
      pagina = as.integer(dades$pagina),
      x = as.numeric(dades$x),
      y = as.numeric(dades$y),
      stringsAsFactors = FALSE
    ))
  })

  # Esborrar una anotació (HTML o PDF) pel seu id
  esborrar_anotacio <- function(target_id) {
    notes_actuals <- anotacions()
    anotacions(notes_actuals[notes_actuals$id != target_id, , drop = FALSE])
  }
  observeEvent(input$esborrar_anotacio_pdf, {
    req(input$esborrar_anotacio_pdf$id)
    esborrar_anotacio(input$esborrar_anotacio_pdf$id)
  })
  observeEvent(input$id_a_esborrar, {
    req(input$id_a_esborrar$id)
    esborrar_anotacio(input$id_a_esborrar$id)
  })

  # Enviar al visor PDF les anotacions existents del document
  observeEvent(input$request_annotations_pdf, {
    req(input$request_annotations_pdf$doc)
    notes_pdf <- notes_document(input$request_annotations_pdf$doc)
    notes_pdf <- notes_pdf[notes_pdf$tipus == "pdf", , drop = FALSE]
    if (nrow(notes_pdf) == 0) return()

    # Convertir a llista per enviar
    notes_list <- lapply(seq_len(nrow(notes_pdf)), function(i) {
      list(
        id = notes_pdf$id[i],
        pagina = notes_pdf$pagina[i],
        x = notes_pdf$x[i],
        y = notes_pdf$y[i],
        text = notes_pdf$text[i],
        usuari = notes_pdf$usuari[i]
      )
    })

    # Enviar via JavaScript a l'iframe
    shinyjs::runjs(sprintf(
      "var iframe = document.getElementById('pdf_viewer');
       if (iframe && iframe.contentWindow) {
         iframe.contentWindow.postMessage({
           type: 'annotations',
           annotations: %s
         }, '*');
       }",
      jsonlite::toJSON(notes_list, auto_unbox = TRUE)
    ))
  })

  # Escriure un document anotat a disc (HTML estàtic o PDF autònom)
  escriure_document_anotat <- function(nom, fitxer) {
    if (documents()[[nom]]$tipus == "pdf") {
      writeLines(generar_pdf_autonom(nom), fitxer, useBytes = TRUE)
    } else {
      writeLines(generar_html_estatic(nom), fitxer, useBytes = TRUE)
    }
  }

  # Descarregar: un document -> HTML anotat; diversos -> ZIP amb tots.
  # Dins del ZIP es conserven els noms originals perquè els enllaços entre
  # capítols continuïn funcionant.
  output$descarregar_html <- downloadHandler(
    filename = function() {
      noms <- names(documents())
      if (length(noms) > 1) {
        paste0("comenta_anotat_", Sys.Date(), ".zip")
      } else if (length(noms) == 1) {
        paste0(tools::file_path_sans_ext(noms[1]), "_", Sys.Date(), "_anotat.html")
      } else {
        "document_anotat.html"
      }
    },
    content = function(file) {
      noms <- names(documents())
      req(length(noms) > 0)
      registrar_us(id_sessio, "descarrega", paste0(length(noms), " document(s)"))

      if (length(noms) == 1) {
        escriure_document_anotat(noms[1], file)
        return(invisible())
      }

      dir_zip <- file.path(tempdir(), paste0("zip_", session$token))
      unlink(dir_zip, recursive = TRUE)
      dir.create(dir_zip)
      on.exit(unlink(dir_zip, recursive = TRUE), add = TRUE)

      fitxers <- vapply(noms, function(nom) {
        # Els PDF es descarreguen com a HTML autònom
        sortida <- if (documents()[[nom]]$tipus == "pdf") paste0(tools::file_path_sans_ext(nom), ".html") else nom
        escriure_document_anotat(nom, file.path(dir_zip, sortida))
        sortida
      }, character(1))

      dir_abans <- setwd(dir_zip)
      on.exit(setwd(dir_abans), add = TRUE)
      utils::zip(file, fitxers, flags = "-q")
    }
  )

  output$avis <- renderText({ status() })
}

# UI com a funció: la petició inicial de la pàgina porta les capçaleres reals
# (IP via Apache, navegador) que Shiny Server no passa a la sessió websocket.
# script_registre() n'envia a la sessió només dades derivades, mai la IP.
# L'idioma surt de ?lang=xx o de l'idioma del navegador (veure idioma_peticio()).
ui <- function(req) {
  tagList(ui_pagina(idioma_peticio(req)), script_registre(req))
}

shinyApp(ui = ui, server = server)

