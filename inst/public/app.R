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
        return TEXT_NOM_USUARI || 'Anònim';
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
                    dibuixarNotaAncorada(n.element_idx, n.text, n.id, n.usuari || 'Anònim');
                }
            });
        }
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
                editorDiv.innerHTML = '<textarea class=\"textarea-simple\" placeholder=\"Escriu un comentari...\"></textarea><button class=\"btn-guardar\">Guardar</button><button class=\"btn-cancelar\">Cancel·lar</button>';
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
        editorDiv.innerHTML = '<textarea class=\"textarea-simple\" placeholder=\"Escriu un comentari...\"></textarea><button class=\"btn-guardar\">Guardar</button><button class=\"btn-cancelar\">Cancel·lar</button>';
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
        nota.title = 'Doble clic per esborrar';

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

ui_pagina <- dashboardPage(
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
          "versió pública · sense persistència"
        )
      )
    )
  ),
  sidebar = dashboardSidebar(
    tags$div(style = "padding: 20px 15px;",
      tags$div(
        style = "background: rgba(255, 193, 7, 0.15); padding: 12px; border-radius: 6px; border-left: 4px solid #ffc107; margin-bottom: 15px;",
        tags$div(style = "color: white; font-size: 12px; font-weight: 600; margin-bottom: 6px;", "⚠️ Avís important"),
        tags$div(style = "color: rgba(255,255,255,0.9); font-size: 10px; line-height: 1.4;",
          "Els documents i anotacions NO es guarden al servidor. Quan tanques el navegador, tot desapareix."
        )
      ),
      textInput("nom_usuari", "👤 El teu nom:"),
      hr(),
      tags$div(style = "margin-bottom: 10px;",
        tags$label(style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 5px; display: block;", "📁 Puja document"),
        fileInput("pujar_html", NULL, accept = c("text/html", ".html", "application/pdf", ".pdf"),
                  buttonLabel = "Seleccionar HTML/PDF",
                  placeholder = "Cap fitxer seleccionat")
      ),
      tags$div(style = "margin: 20px 0; border-top: 2px solid rgba(255,255,255,0.3);"),

      # === Secció IA ===
      tags$div(
        style = "background: rgba(156, 39, 176, 0.2); padding: 12px; border-radius: 8px; margin-bottom: 15px; border-left: 4px solid #9c27b0;",
        tags$div(
          style = "display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px;",
          tags$label(style = "color: white; font-weight: 600; font-size: 13px; margin: 0;", "🤖 Assistent IA"),
          actionButton("toggle_ia_config_pub", "⚙️", class = "btn-xs",
                      style = "background: rgba(255,255,255,0.3); border: none; color: white; padding: 4px 8px; border-radius: 4px;")
        ),
        conditionalPanel(
          condition = "input.toggle_ia_config_pub % 2 == 1",
          selectInput("ia_model_pub", "Model:",
                     choices = c("Selecciona..." = "", "Gemini Flash (Google)" = "gemini", "Ollama Local" = "ollama"),
                     selectize = FALSE),
          conditionalPanel(
            condition = "input.ia_model_pub == 'ollama'",
            uiOutput("ollama_model_selector_pub")
          ),
          conditionalPanel(
            condition = "input.ia_model_pub == 'gemini'",
            # Models gratuïts; "Automàtic" prova'ls per ordre si un està saturat
            selectInput("gemini_model_pub", "Model Gemini:",
                       choices = c(list("Automàtic (recomanat)" = "auto"), GEMINI_MODELS_GRATUITS),
                       selected = "auto",
                       selectize = FALSE),
            textInput("gemini_api_key_pub", "API Key:",
                     placeholder = "AIzaSy...",
                     value = ""),
            tags$a(href = "https://makersuite.google.com/app/apikey", target = "_blank",
                  style = "color: white; font-size: 9px; text-decoration: underline;",
                  "Obtenir API key gratuïta")
          ),
          selectInput("ia_idioma_pub", "Idioma resposta / traducció:",
                     choices = c("Català" = "catala", "Español" = "espanyol", "English" = "angles"),
                     selected = "catala",
                     selectize = FALSE),
          numericInput( 
            "ia_max_paraules",
            "Màx. paraules resposta:", 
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
            "⚠️ Gemini envia les dades a Google. No hi enganxis dades clíniques identificables; per a dades sensibles fes servir Ollama (local)."
          )
        ),
        textAreaInput("text_resumir_pub", "Text a analitzar (opcional):",
                     placeholder = "Enganxa text/dades d'informe, o escriu una pregunta...",
                     rows = 3),
        textAreaInput("ia_instruccio_pub", "Instrucció per a la IA:",
                     placeholder = "Ex.: Quins gens surten sobreexpressats i què impliquen?",
                     rows = 3),
        # Plantilles: només omplen el camp d'instrucció (editable)
        tags$div(style = "display: flex; flex-wrap: wrap; gap: 4px; margin-bottom: 5px;",
                 box(
                   background = "info", 
                   width = 12, 
                   title = "Prompts predefinits",
                   div(
                     style = "display: flex; flex-wrap: wrap; gap: 10px 14px; align-items: center;",
                     actionLink("plantilla_consulta", "💬 Consulta", style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_resumir", "📝 Resumir", style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_interpretar", "🔍 Interpretar", style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_analitzar", "📊 Analitzar", style = "color: white; font-size: 11px; white-space: nowrap;"),
                     actionLink("plantilla_recomanar", "💡 Recomanar", style = "color: white; font-size: 11px; white-space: nowrap;")
                   )
                 )
        ),
        checkboxInput("ia_anotar_pub", "Afegir resultat com a anotació", value = TRUE),
        tags$div(style = "display: flex; gap: 5px; margin-top: 5px;",
          actionButton("executar_ia_pub", "▶ Executar",
                      class = "btn-success btn-sm",
                      style = "width: 100%; font-weight: 600; font-size: 11px;"),
          actionButton("traduir_ia_pub", "🌐 Traduir",
                      class = "btn-info btn-sm",
                      style = "width: 100%; font-weight: 600; font-size: 11px;")),
        tags$div(id = "resum_resultat_pub",
                style = "margin-top: 10px; padding: 8px; background: rgba(255,255,255,0.95); border-radius: 6px; display: none; color: #2c3e50; font-size: 11px;")
      ),

      tags$div(style = "margin: 20px 0; border-top: 2px solid rgba(255,255,255,0.3);"),
      tags$label(style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 10px; display: block;", "💾 Descarregar"),
      downloadButton("descarregar_html", "Descarregar HTML anotat",
                    icon = icon("download"),
                    class = "btn-success",
                    style = "width: 100%; margin: 0;"),
      br(), br(),
      textOutput("avis"),
      tags$div(
        style = "color: rgba(255,255,255,0.7); font-size: 9px; margin-top: 15px;",
        "📊 Aquesta app registra estadístiques d'ús anònimes (ubicació aproximada per país i regió). No es desen IP ni continguts.",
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

    # Carregar JavaScript d'auto-interpretació
    tags$head(
      tags$script(src = "auto_interpret.js")
    ),

    box(
      width = 12,
      status = NULL,
      solidHeader = FALSE,
      collapsible = FALSE,
      uiOutput("visor")
    ),
    tags$div(
      style = "position: fixed; bottom: 0; left: 0; right: 0; background: rgba(255,255,255,0.95); padding: 10px; text-align: center; font-size: 11px; color: #666; border-top: 1px solid #dee2e6; z-index: 1000; backdrop-filter: blur(5px);",
      HTML('Comenta v1.0.0 | <a href="https://github.com/idisba/comenta" target="_blank" style="color: #007bff;">GitHub</a> | MIT License | IDISBA Bioinformàtica')
    )
  )
)

server <- function(input, output, session) {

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
  document_html <- reactiveVal(NULL)
  nom_document <- reactiveVal(NULL)
  tipus_document <- reactiveVal(NULL) # "html" o "pdf"
  # Comptador de pujades: força el re-render del visor encara que es torni a
  # pujar un fitxer amb el mateix nom
  versio_document <- reactiveVal(0)
  pdf_base64 <- reactiveVal(NULL) # PDF codificat en base64
  pdf_temp_path <- reactiveVal(NULL) # Ruta temporal del PDF

  anotacions <- reactiveVal(data.frame(
    id = character(),
    text = character(),
    element_idx = integer(),
    usuari = character(),
    tipus = character(),
    pagina = integer(),
    x = numeric(),
    y = numeric(),
    stringsAsFactors = FALSE
  ))

  status <- reactiveVal("")

  # === Secció IA ===

  # Selector de models Ollama
  output$ollama_model_selector_pub <- renderUI({
    if (ia_ollama_disponible) {
      models <- ollama_llistar_models()

      if (length(models) > 0) {
        model_recomanat <- ollama_model_recomanat()

        selectInput("ollama_model_pub", "Model Ollama:",
                   choices = setNames(models, models),
                   selected = model_recomanat,
                   selectize = FALSE)
      } else {
        tags$div(
          style = "color: rgba(255,255,255,0.9); font-size: 10px; padding: 5px;",
          "⚠️ Cap model instal·lat"
        )
      }
    } else {
      tags$div(
        style = "color: rgba(255,255,255,0.9); font-size: 10px; padding: 5px;",
        "❌ Ollama no disponible"
      )
    }
  })

  # Estat de configuració IA
  output$ia_status_text_pub <- renderUI({
    model <- input$ia_model_pub

    if (is.null(model) || model == "") {
      return(tags$div(
        style = "color: rgba(255,255,255,0.85); font-size: 9px; margin-top: 8px;",
        "Selecciona un model per activar l'assistent IA"
      ))
    }

    if (model == "gemini") {
      api_key <- input$gemini_api_key_pub

      if (is.null(api_key) || api_key == "") {
        return(tags$div(
          style = "color: #ffc107; font-size: 9px; margin-top: 8px;",
          "⚠️ Introdueix l'API key de Gemini"
        ))
      } else {
        return(tags$div(
          style = "color: #4caf50; font-size: 9px; margin-top: 8px;",
          "✅ Gemini configurat (gratuït, 1M tokens/mes)"
        ))
      }
    } else if (model == "ollama") {
      if (ia_ollama_disponible) {
        return(tags$div(
          style = "color: #4caf50; font-size: 9px; margin-top: 8px;",
          "✅ Ollama disponible (100% local, privat)"
        ))
      } else {
        return(tags$div(
          style = "color: #ffc107; font-size: 9px; margin-top: 8px;",
          "❌ Ollama no disponible"
        ))
      }
    }
  })

  # --- Helpers IA ---
  # Valida el model triat i prepara la clau. Retorna proveïdor, model i nom
  config_ia <- function() {
    proveidor <- input$ia_model_pub
    if (is.null(proveidor) || proveidor == "") {
      stop("Selecciona un model d'IA (⚙️ a la secció Assistent IA)")
    }
    if (proveidor == "gemini") {
      api_key <- input$gemini_api_key_pub
      if (is.null(api_key) || api_key == "") stop("Introdueix l'API key de Gemini")
      Sys.setenv(GEMINI_API_KEY = api_key)
      return(list(proveidor = "gemini", model = input$gemini_model_pub %||% "auto", nom = "Gemini"))
    }
    if (!ia_ollama_disponible) stop("Ollama no està disponible")
    model <- input$ollama_model_pub
    if (is.null(model) || model == "") stop("Selecciona un model d'Ollama")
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
        paste0("⚠️ ", triat, " no disponible ara mateix; s'ha fet servir ", usat),
        type = "warning", duration = 6
      )
    } else {
      showNotification(paste0("✅ Fet amb ", usat), type = "message", duration = 4)
    }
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
            error: 'No s\\'ha trobat el text al document', _timestamp: Date.now()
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
    })();", js_str(text_buscar), js_str(resultat)))
  }

  # Executar una crida IA amb barra de progrés, resultat i anotació opcional
  # text_obligatori: FALSE per a consultes (n'hi ha prou amb la instrucció)
  # anotar: FALSE quan el text no prové del document (consulta)
  executar_ia <- function(missatge, titol, crida, text_obligatori = TRUE, anotar = TRUE, accio = "") {
    text <- trimws(input$text_resumir_pub %||% "")
    if (text_obligatori && nchar(text) < 2) {
      showNotification("⚠️ Escriu o enganxa el text", type = "warning", duration = 3)
      return(invisible())
    }
    withProgress(message = missatge, value = 0.3, {
      tryCatch({
        cfg <- config_ia()
        resultat <- crida(text, cfg)
        incProgress(0.6)
        mostrar_resultat_ia(titol, resultat)
        if (anotar && isTRUE(input$ia_anotar_pub) && text != "") anotar_resultat_ia(text, resultat)
        notificar_model(cfg, resultat, accio)
      }, error = function(e) {
        registrar_us(id_sessio, "error_ia", paste0(accio, " | ", conditionMessage(e)))
        showNotification(
          HTML(paste0("<strong>❌ Error IA:</strong><br>", gsub("\n", "<br>", htmltools::htmlEscape(conditionMessage(e))))),
          type = "error", duration = 10
        )
      })
    })
  }

  # Plantilles: omplen el camp d'instrucció (l'usuari la pot editar)
  lapply(names(PLANTILLES_IA), function(nom) {
    observeEvent(input[[paste0("plantilla_", nom)]], {
      updateTextAreaInput(session, "ia_instruccio_pub", value = PLANTILLES_IA[[nom]])
    })
  })

  # Executar instrucció lliure
  # Executar: amb text + instrucció analitza el text; amb només un dels dos
  # camps (o la plantilla Consulta) fa una consulta lliure a la IA
  observeEvent(input$executar_ia_pub, {
    instruccio <- trimws(input$ia_instruccio_pub %||% "")
    text <- trimws(input$text_resumir_pub %||% "")
    if (instruccio == "" && text == "") {
      showNotification("⚠️ Escriu una consulta o un text a analitzar", type = "warning", duration = 3)
      return()
    }
    consulta <- es_consulta(text, instruccio)
    executar_ia(
      if (consulta) "💬 Consultant la IA..." else "🤖 Analitzant amb IA...",
      if (consulta) "💬 Resposta a la consulta:" else "🤖 Resposta:",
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
    executar_ia("🌐 Traduint...", "🌐 Traducció:", function(text, cfg) {
      traduir_ia(text, cfg$proveidor, cfg$model,
                 idioma_desti = input$ia_idioma_pub %||% "catala")
    }, accio = "traduccio")
  })

  # Gestió d'errors de l'anotació automàtica
  observeEvent(input$ia_anotacio_error, {
    req(input$ia_anotacio_error$error)

    showNotification(
      HTML(paste0(
        "<strong>⚠️ No s'ha pogut afegir automàticament</strong><br>",
        input$ia_anotacio_error$error, "<br><br>",
        "<small>Pots copiar el resum manualment i afegir-lo clicant l'element del document</small>"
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
      interpretar = "🔍 Interpretant",
      analitzar   = "📊 Analitzant",
      recomanar   = "💡 Generant recomanacions",
      resumir     = "📝 Resumint",
      traduir     = "🌐 Traduint",
      "🤖 Consultant la IA"
    )

    withProgress(message = paste0(missatge, "..."), value = 0.3, {
      tryCatch({
        cfg <- config_ia()
        idioma <- input$ia_idioma_pub %||% "catala"

        if (accio == "traduir") {
          resultat <- traduir_ia(element$dades, cfg$proveidor, cfg$model, idioma_desti = idioma)
        } else {
          # Instrucció: la lliure enviada des de l'element o la plantilla de l'acció
          instruccio <- if (accio == "lliure") element$instruccio else PLANTILLES_IA[[accio]]
          if (is.null(instruccio) || trimws(instruccio) == "") {
            stop("Escriu una instrucció a la secció 🤖 Assistent IA")
          }
          # Indicar el tipus de contingut (taula, gràfic, secció...) al model
          contingut <- paste0("[Tipus de contingut: ", element$tipus_dades %||% "general", "]\n", element$dades)
          resultat <- consulta_ia(contingut, instruccio, cfg$proveidor, cfg$model,
                                  idioma = idioma, max_paraules = max_par())
        }

        incProgress(0.6)

        if (!is.null(resultat) && nchar(resultat) > 0) {
          runjs(sprintf(
            "mostrarResultatInterpretacio(%s, %s, %s);",
            js_str(element$element_id), js_str(a_html(resultat)), js_str(accio)
          ))
          notificar_model(cfg, resultat, paste0("element:", accio))
        }

      }, error = function(e) {
        registrar_us(id_sessio, "error_ia", paste0("element:", accio, " | ", conditionMessage(e)))
        runjs(sprintf("amagarLoadingElement(%s);", js_str(element$element_id)))
        showNotification(
          HTML(paste0("<strong>❌ Error:</strong><br>", gsub("\n", "<br>", htmltools::htmlEscape(conditionMessage(e))))),
          type = "error", duration = 10
        )
      })
    })
  })

  # Fer accessible el directori www
  addResourcePath("www", normalizePath("www"))

  # Pujar document
  observeEvent(input$pujar_html, {
    req(input$pujar_html)

    tryCatch({
      extension <- tolower(tools::file_ext(input$pujar_html$name))
      registrar_us(id_sessio, "document", extension)

      if (extension == "pdf") {
        # Guardar PDF temporalment
        pdf_temp <- file.path(dir_temp_session, input$pujar_html$name)
        file.copy(input$pujar_html$datapath, pdf_temp, overwrite = TRUE)

        # També guardar en base64 per exportació
        pdf_data <- base64enc::base64encode(pdf_temp)
        pdf_base64(pdf_data)
        pdf_temp_path(pdf_temp)
        document_html(NULL)
        tipus_document("pdf")
        status(paste0("✅ PDF carregat: ", input$pujar_html$name))
      } else {
        # Carregar HTML
        html_content <- paste(readLines(input$pujar_html$datapath, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
        document_html(html_content)
        pdf_base64(NULL)
        pdf_temp_path(NULL)
        tipus_document("html")
        status(paste0("✅ HTML carregat: ", input$pujar_html$name))
      }

      nom_document(input$pujar_html$name)
      versio_document(versio_document() + 1)

      # Reiniciar anotacions
      anotacions(data.frame(
        id = character(),
        text = character(),
        element_idx = integer(),
        usuari = character(),
        tipus = character(),
        pagina = integer(),
        x = numeric(),
        y = numeric(),
        stringsAsFactors = FALSE
      ))

    }, error = function(e) {
      status(paste0("❌ Error: ", conditionMessage(e)))
    })
  })

  # Generar HTML dinàmic (només al carregar document, no per cada anotació)
  generar_html_visor <- function() {
    req(document_html())

    html_base <- document_html()
    # Obtenir anotacions guardades
    notes <- anotacions()

    usuari <- if (!is.null(input$nom_usuari) && input$nom_usuari != "") {
      trimws(input$nom_usuari)
    } else {
      "Anònim"
    }

    js_notes <- jsonlite::toJSON(notes, auto_unbox = FALSE)
    js_usuari <- jsonlite::toJSON(usuari, auto_unbox = TRUE)

    js_injectable <- sub("TEXT_JSON_NOTES", js_notes, JS_VISOR_LIVE, fixed = TRUE)
    js_injectable <- sub("TEXT_NOM_USUARI", js_usuari, js_injectable, fixed = TRUE)

    html_final <- sub("</body>", paste0(js_injectable, "</body>"), html_base, ignore.case = TRUE)
    if(html_base == html_final) html_final <- paste0(html_base, js_injectable)

    return(html_final)
  }

  # Generar HTML estàtic per descàrrega
  generar_html_estatic <- function() {
    req(document_html())

    html_base <- document_html()
    notes <- anotacions()

    js_notes <- jsonlite::toJSON(notes, auto_unbox = FALSE)
    js_injectable <- sub("TEXT_JSON_NOTES", js_notes, JS_EXPORTACIO_ESTATIC, fixed = TRUE)

    html_final <- sub("</body>", paste0(js_injectable, "</body>"), html_base, ignore.case = TRUE)
    if(html_base == html_final) html_final <- paste0(html_base, js_injectable)

    return(html_final)
  }

  # Generar HTML autònom amb PDF incrustat
  generar_pdf_autonom <- function() {
    req(pdf_base64())

    tryCatch({
      # Llegir el template
      template_path <- "template_pdf_autonom.html"
      if (!file.exists(template_path)) {
        cat("❌ No es troba el template:", template_path, "\n")
        return("")
      }

      template <- paste(readLines(template_path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")

      pdf_data_uri <- paste0("data:application/pdf;base64,", pdf_base64())

      # Obtenir anotacions PDF
      notes <- anotacions()
      notes_pdf <- notes[notes$tipus == "pdf", ]

      # Substituir placeholders
      html_final <- template
      html_final <- gsub("{{TITLE}}", nom_document(), html_final, fixed = TRUE)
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
    tipus_document()
    nom_document()
    versio_document()

    if (is.null(tipus_document())) {
      return(tags$div(
        # style = "text-align: center; padding: 500px 20px;",
        # Ho trec del gemini
        style="display: flex; flex-direction: column; justify-content: center; align-items: center; min-height: 100vh; padding: 20px; text-align: center;",
        tags$h3(style = "color: #95a5a6;", "📄 Puja un document HTML/PDF per començar"),
        tags$p(style = "color: #bdc3c7; font-size: 14px;",
               "Utilitza el selector de fitxers a la barra lateral")
      ))
    }

    if (isolate(tipus_document()) == "pdf") {
      # Visor PDF interactiu
      nom_usuari_actual <- if (!is.null(isolate(input$nom_usuari)) && isolate(input$nom_usuari) != "") {
        isolate(input$nom_usuari)
      } else {
        "Anònim"
      }

      # URL relativa al PDF temporal
      pdf_url <- paste0("temp/", session$token, "/", isolate(nom_document()))

      tags$iframe(
        id = "pdf_viewer",
        src = paste0("www/pdf_viewer.html?file=", URLencode(pdf_url, reserved = TRUE),
                     "&doc=", URLencode(isolate(nom_document()), reserved = TRUE),
                     "&user=", URLencode(nom_usuari_actual, reserved = TRUE)),
        style = "width: 100%; height: calc(100vh - 180px); border: 1px solid #dee2e6; background: white;"
      )
    } else {
      # Mostrar visor HTML - usar isolate per no regenerar amb cada anotació
      tags$iframe(
        id = "iframe_document",
        srcdoc = isolate(generar_html_visor()),
        style = "width: 100%; height: calc(100vh - 180px); border: 1px solid #dee2e6; background: white;"
      )
    }
  })

  # Guardar anotació HTML
  observeEvent(input$guardar_anotacio, {
    cat("📡 Event guardar_anotacio rebut!\n")

    dades <- input$guardar_anotacio
    registrar_us(id_sessio, "anotacio")
    cat("   ID:", dades$id, "\n")
    cat("   Text:", substr(dades$text, 1, 50), "...\n")
    cat("   Element idx:", dades$element_idx, "\n")

    req(dades$text)

    usuari <- if (!is.null(input$nom_usuari) && input$nom_usuari != "") {
      trimws(input$nom_usuari)
    } else {
      "Anònim"
    }

    notes_actuals <- anotacions()
    nova_fila <- data.frame(
      id = as.character(dades$id),
      text = as.character(dades$text),
      element_idx = as.integer(dades$element_idx),
      usuari = as.character(usuari),
      tipus = "html",
      pagina = NA_integer_,
      x = NA_real_,
      y = NA_real_,
      stringsAsFactors = FALSE
    )

    anotacions(rbind(notes_actuals, nova_fila))
    cat("✅ Anotació guardada! Total anotacions:", nrow(anotacions()), "\n")
  })

  # Guardar anotació PDF
  observeEvent(input$guardar_anotacio_pdf, {
    dades <- input$guardar_anotacio_pdf
    req(dades$text)

    usuari <- if (!is.null(input$nom_usuari) && input$nom_usuari != "") {
      trimws(input$nom_usuari)
    } else {
      "Anònim"
    }

    notes_actuals <- anotacions()
    nova_fila <- data.frame(
      id = as.character(dades$id),
      text = as.character(dades$text),
      element_idx = NA_integer_,
      usuari = as.character(usuari),
      tipus = "pdf",
      pagina = as.integer(dades$pagina),
      x = as.numeric(dades$x),
      y = as.numeric(dades$y),
      stringsAsFactors = FALSE
    )

    anotacions(rbind(notes_actuals, nova_fila))
  })

  # Esborrar anotació PDF
  observeEvent(input$esborrar_anotacio_pdf, {
    req(input$esborrar_anotacio_pdf$id)
    target_id <- input$esborrar_anotacio_pdf$id
    notes_actuals <- anotacions()

    if (nrow(notes_actuals) > 0) {
      notes_filtrades <- notes_actuals[notes_actuals$id != target_id, ]
      anotacions(notes_filtrades)
    }
  })

  # Esborrar anotació
  observeEvent(input$id_a_esborrar, {
    req(input$id_a_esborrar$id)
    target_id <- input$id_a_esborrar$id
    notes_actuals <- anotacions()

    if (nrow(notes_actuals) > 0) {
      notes_filtrades <- notes_actuals[notes_actuals$id != target_id, ]
      anotacions(notes_filtrades)
    }
  })

  # Enviar anotacions PDF existents al visor
  observeEvent(input$request_annotations_pdf, {
    req(input$request_annotations_pdf$doc)
    doc_name <- input$request_annotations_pdf$doc

    notes <- anotacions()

    if (nrow(notes) > 0 && "tipus" %in% names(notes)) {
      notes_pdf <- notes[notes$tipus == "pdf", ]

      if (nrow(notes_pdf) > 0) {
        # Convertir a llista per enviar
        notes_list <- lapply(1:nrow(notes_pdf), function(i) {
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
        js_code <- sprintf(
          "var iframe = document.getElementById('pdf_viewer');
           if (iframe && iframe.contentWindow) {
             iframe.contentWindow.postMessage({
               type: 'annotations',
               annotations: %s
             }, '*');
           }",
          jsonlite::toJSON(notes_list, auto_unbox = TRUE)
        )

        shinyjs::runjs(js_code)
      }
    }
  })

  
  # Descarregar HTML anotat
  output$descarregar_html <- downloadHandler(
    filename = function() {
      if (!is.null(nom_document())) {
        nom_base <- tools::file_path_sans_ext(nom_document())
        paste0(nom_base,"_",Sys.Date(), "_anotat.html")
      } else {
        "document_anotat.html"
      }
    },
    content = function(file) {
      registrar_us(id_sessio, "descarrega", tipus_document())
      if (tipus_document() == "pdf") {
        # Generar HTML autònom amb PDF incrustat
        writeLines(generar_pdf_autonom(), file, useBytes = TRUE)
      } else {
        # Generar HTML estàtic
        writeLines(generar_html_estatic(), file)
      }
    }
  )

  output$avis <- renderText({ status() })
}

# UI com a funció: la petició inicial de la pàgina porta les capçaleres reals
# (IP via Apache, navegador) que Shiny Server no passa a la sessió websocket.
# script_registre() n'envia a la sessió només dades derivades, mai la IP.
ui <- function(req) {
  tagList(ui_pagina, script_registre(req))
}

shinyApp(ui = ui, server = server)

