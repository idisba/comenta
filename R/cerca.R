# Cerca d'una paraula o expressió en tots els documents carregats (HTML i PDF)
#
# El text de cada document s'extreu una sola vegada, en pujar-lo
# (text_cerca_html / text_cerca_pdf), i la cerca es fa sobre aquest text.
# La cerca no distingeix majúscules ni accents.
#
# Perquè el visor pugui saltar a l'aparició exacta:
#   - HTML: k = ordre de l'aparició dins el document, comptant els nodes de
#     text igual que el JavaScript del visor (mateixes exclusions)
#   - PDF:  pagina + k = ordre de l'aparició dins la pàgina

# Elements que no compten com a contingut (menús, índex de Quarto, codi JS...)
XPATH_TEXT_CERCA <- paste0(
  ".//text()[normalize-space(.) != '' and not(ancestor::script or ancestor::style or ",
  "ancestor::noscript or ancestor::template or ancestor::nav or ancestor::textarea or ",
  "ancestor::button or ancestor::*[@id='TOC' or @id='quarto-sidebar' or ",
  "@id='quarto-margin-sidebar' or @id='quarto-header'])]"
)
XPATH_BLOC_CERCA <- paste0(
  "ancestor::*[self::p or self::li or self::td or self::th or self::dd or self::dt or ",
  "self::figcaption or self::caption or self::blockquote or self::pre or ",
  "self::h1 or self::h2 or self::h3 or self::h4 or self::h5 or self::h6][1]"
)

#' Normalitzar per a la cerca: minúscules i sense accents
#'
#' Conserva la llargada del text (les posicions coincideixen amb l'original)
#' en gairebé tots els casos; si no, només passa a minúscules.
#'
#' @param x Vector de text
#' @return Vector normalitzat
normalitzar_cerca <- function(x) {
  sense_accents <- stringi::stri_trans_general(x, "Any-NFD; [:Nonspacing Mark:] Remove; Any-NFC")
  sense_accents <- tolower(sense_accents)
  diferents <- nchar(sense_accents) != nchar(x)
  sense_accents[diferents] <- tolower(x[diferents])
  sense_accents
}

#' Patró regex (ICU) per a un terme de cerca
#'
#' @param terme Terme de cerca
#' @param paraula_sencera Només paraules senceres
#' @return Patró per a stringi
patro_cerca <- function(terme, paraula_sencera = FALSE) {
  literal <- paste0("\\Q", gsub("\\E", "", normalitzar_cerca(terme), fixed = TRUE), "\\E")
  if (paraula_sencera) {
    literal <- paste0("(?<![\\p{L}\\p{N}_])", literal, "(?![\\p{L}\\p{N}_])")
  }
  literal
}

#' Extreure el text d'un document HTML per a la cerca
#'
#' @param html Contingut HTML (text)
#' @return data.frame amb una fila per node de text: text, context (text del
#'   paràgraf, si el node és curt) i seccio (títol més proper)
text_cerca_html <- function(html) {
  buit <- data.frame(text = character(), context = character(), seccio = character(),
                     stringsAsFactors = FALSE)
  doc <- tryCatch(xml2::read_html(html), error = function(e) NULL)
  if (is.null(doc)) return(buit)
  cos <- xml2::xml_find_first(doc, "//body")
  if (inherits(cos, "xml_missing")) cos <- doc

  # Títols i nodes de text en ordre del document
  nodes <- xml2::xml_find_all(cos, paste0(
    ".//h1 | .//h2 | .//h3 | .//h4 | ", XPATH_TEXT_CERCA
  ))
  if (length(nodes) == 0) return(buit)

  es_titol <- xml2::xml_type(nodes) == "element"
  textos <- xml2::xml_text(nodes)
  # Secció actual: l'últim títol vist
  titols <- ifelse(es_titol, gsub("\\s+", " ", trimws(textos)), NA_character_)
  seccio <- titols
  for (i in seq_along(seccio)) {
    if (is.na(seccio[i])) seccio[i] <- if (i == 1) "" else seccio[i - 1]
  }

  nodes_text <- nodes[!es_titol]
  text <- textos[!es_titol]
  # Context: el paràgraf sencer quan el node és curt (p. ex. una paraula en cursiva)
  blocs <- xml2::xml_find_first(nodes_text, XPATH_BLOC_CERCA)
  context <- ifelse(nchar(text) < 80 & !is.na(xml2::xml_name(blocs)),
                    gsub("\\s+", " ", xml2::xml_text(blocs)), NA_character_)

  data.frame(text = text, context = context, seccio = seccio[!es_titol],
             stringsAsFactors = FALSE)
}

#' Extreure el text d'un PDF per a la cerca (una fila per pàgina)
#'
#' @param ruta Ruta del PDF
#' @return data.frame amb text i pagina (buit si no hi ha pdftools o el PDF no té text)
text_cerca_pdf <- function(ruta) {
  buit <- data.frame(text = character(), pagina = integer(), stringsAsFactors = FALSE)
  if (!requireNamespace("pdftools", quietly = TRUE)) return(buit)
  pagines <- tryCatch(pdftools::pdf_text(ruta), error = function(e) character())
  if (length(pagines) == 0) return(buit)
  data.frame(text = gsub("\\s+", " ", pagines), pagina = seq_along(pagines),
             stringsAsFactors = FALSE)
}

#' Fragment de text al voltant d'una aparició
#'
#' @param text Text on s'ha trobat
#' @param inici,fi Posicions de l'aparició
#' @param context Caràcters a cada costat
#' @return list(abans, terme, despres)
fragment_cerca <- function(text, inici, fi, context = 60) {
  abans <- gsub("\\s+", " ", substr(text, max(1, inici - context), inici - 1))
  despres <- gsub("\\s+", " ", substr(text, fi + 1, fi + context))
  list(
    abans = paste0(if (inici - context > 1) "…" else "", abans),
    terme = substr(text, inici, fi),
    despres = paste0(despres, if (fi + context < nchar(text)) "…" else "")
  )
}

#' Buscar un terme en tots els documents
#'
#' @param textos Llista amb nom = document i valor = list(tipus = "html"/"pdf",
#'   text = data.frame de text_cerca_html() o text_cerca_pdf())
#' @param terme Paraula o expressió
#' @param paraula_sencera Només paraules senceres
#' @param maxim Màxim d'aparicions retornades
#' @return data.frame: doc, tipus, seccio, pagina, k, abans, coincidencia, despres;
#'   atribut "total" amb el nombre total d'aparicions
cercar_documents <- function(textos, terme, paraula_sencera = FALSE, maxim = 300) {
  patro <- patro_cerca(terme, paraula_sencera)
  files <- list()
  total <- 0

  for (nom in names(textos)) {
    tipus <- textos[[nom]]$tipus
    taula <- textos[[nom]]$text
    if (is.null(taula) || nrow(taula) == 0) next

    llocs <- stringi::stri_locate_all_regex(normalitzar_cerca(taula$text), patro,
                                            omit_no_match = TRUE)
    k_doc <- 0
    for (i in seq_along(llocs)) {
      loc <- llocs[[i]]
      if (nrow(loc) == 0) next
      for (j in seq_len(nrow(loc))) {
        k_doc <- k_doc + 1
        total <- total + 1
        if (length(files) >= maxim) next

        # Fragment: del paràgraf (si el node era curt) o del mateix text
        font <- taula$text[i]
        inici <- loc[j, "start"]
        fi <- loc[j, "end"]
        if (tipus == "html" && !is.na(taula$context[i])) {
          loc_ctx <- stringi::stri_locate_first_regex(normalitzar_cerca(taula$context[i]), patro)
          if (!is.na(loc_ctx[1, "start"])) {
            font <- taula$context[i]
            inici <- loc_ctx[1, "start"]
            fi <- loc_ctx[1, "end"]
          }
        }
        frag <- fragment_cerca(font, inici, fi)

        files[[length(files) + 1]] <- data.frame(
          doc = nom,
          tipus = tipus,
          seccio = if (tipus == "html") taula$seccio[i] else "",
          pagina = if (tipus == "pdf") taula$pagina[i] else NA_integer_,
          # HTML: ordre dins el document; PDF: ordre dins la pàgina
          k = if (tipus == "html") k_doc else j,
          abans = frag$abans,
          coincidencia = frag$terme,
          despres = frag$despres,
          stringsAsFactors = FALSE
        )
      }
    }
  }

  resultat <- if (length(files) > 0) do.call(rbind, files) else
    data.frame(doc = character(), tipus = character(), seccio = character(),
               pagina = integer(), k = integer(), abans = character(),
               coincidencia = character(), despres = character(),
               stringsAsFactors = FALSE)
  attr(resultat, "total") <- total
  resultat
}

#' Panell HTML amb els resultats de la cerca
#'
#' Cada resultat és un enllaç que envia input$anar_cerca (índex de la fila).
#'
#' @param resultats data.frame de cercar_documents()
#' @param terme Terme cercat
#' @param tx Funció de traducció de la sessió (clau, ...)
#' @return tag div
panell_resultats_cerca <- function(resultats, terme, tx) {
  total <- attr(resultats, "total") %||% nrow(resultats)
  tancar <- shiny::tags$a(
    href = "#", style = "float: right; color: #6c757d; text-decoration: none;",
    title = tx("cerca_tancar"),
    onclick = "Shiny.setInputValue('tancar_cerca', Date.now()); return false;",
    "✖"
  )
  estil_panell <- "background: #fffbea; border: 1px solid #f0d878; border-radius: 6px; padding: 10px 14px; margin-bottom: 10px; max-height: 260px; overflow-y: auto; font-size: 13px;"

  if (nrow(resultats) == 0) {
    return(shiny::tags$div(style = estil_panell, tancar, tx("cerca_cap", terme = terme)))
  }

  n_docs <- length(unique(resultats$doc))
  capcalera <- shiny::tags$div(
    style = "font-weight: 600; margin-bottom: 6px;",
    tancar,
    tx("cerca_resum", n = total, terme = terme, d = n_docs),
    if (total > nrow(resultats)) shiny::tags$span(
      style = "font-weight: normal; color: #856404;", " (", tx("cerca_limit", max = nrow(resultats)), ")"
    )
  )

  grups <- lapply(unique(resultats$doc), function(nom) {
    files <- which(resultats$doc == nom)
    icona <- if (resultats$tipus[files[1]] == "pdf") "\U0001F4D5" else "\U0001F4C4"
    shiny::tags$div(
      style = "margin-bottom: 8px;",
      shiny::tags$div(style = "font-weight: 600; color: #2c3e50;",
                      icona, " ", nom, " (", length(files), ")"),
      lapply(files, function(i) {
        r <- resultats[i, ]
        lloc <- if (r$tipus == "pdf") tx("cerca_pagina", p = r$pagina) else r$seccio
        shiny::tags$a(
          href = "#",
          style = "display: block; padding: 2px 0 2px 14px; color: #333; text-decoration: none; border-left: 2px solid #f0d878; margin: 2px 0;",
          onclick = sprintf("Shiny.setInputValue('anar_cerca', %d, {priority: 'event'}); return false;", i),
          if (!is.null(lloc) && nzchar(lloc)) shiny::tags$span(style = "color: #6c757d; font-size: 11px; margin-right: 6px;", lloc),
          r$abans,
          shiny::tags$mark(style = "background: #ffe066; padding: 0;", r$coincidencia),
          r$despres
        )
      })
    )
  })

  shiny::tags$div(style = estil_panell, capcalera, grups)
}

#' Bloc de cerca per a la barra lateral (fons fosc)
#'
#' @param tx Funció de traducció (clau, ...)
#' @return tagList
ui_cerca <- function(tx) {
  shiny::tags$div(
    style = "margin-bottom: 10px;",
    shiny::tags$label(
      style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 5px; display: block;",
      tx("cerca_titol")
    ),
    shiny::tags$div(
      style = "display: flex; gap: 4px;",
      shiny::tags$input(id = "cerca_text", type = "text", class = "form-control form-control-sm",
                        placeholder = tx("cerca_ph"), style = "flex: 1;"),
      shiny::actionButton("cerca_executar", "\U0001F50E", class = "btn-sm btn-warning",
                          title = tx("cerca_btn"))
    ),
    shiny::tags$div(
      style = "color: white; font-size: 12px; margin-top: 4px;",
      shiny::checkboxInput("cerca_paraula", tx("cerca_paraula"), value = FALSE)
    )
  )
}

#' JavaScript de la cerca (pàgina principal)
#'
#' Defineix les funcions que marquen les aparicions dins de l'iframe del visor
#' (HTML) o que els visors PDF criden des de dins (window.parent.comentaMarcar).
#' La normalització (minúscules, sense accents) és la mateixa que
#' normalitzar_cerca(), perquè l'ordre k de les aparicions coincideixi.
#'
#' @return tag script
script_cerca <- function() {
  shiny::tags$script(shiny::HTML(r"(
(function() {
  // Minúscules i sense accents
  function normalitzar(s) {
    return s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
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
)"))
}

#' Lògica de servidor de la cerca (comuna a l'app pública i a l'app PDF)
#'
#' Escolta input$cerca_terme, input$anar_cerca i input$tancar_cerca i
#' dibuixa output$resultats_cerca.
#'
#' @param input,output,session Objectes de la sessió Shiny
#' @param textos Reactive amb list(nom = list(tipus, text)) de tots els documents
#' @param doc_actiu Reactive amb el nom del document actiu
#' @param obrir_doc Funció(nom) que canvia el document actiu
#' @param tx Funció de traducció (clau, ...)
#' @param registrar Funció(esdeveniment, detall) per al registre d'ús
servidor_cerca <- function(input, output, session, textos, doc_actiu, obrir_doc, tx,
                           registrar = function(...) invisible()) {
  estat <- shiny::reactiveVal(NULL)

  shiny::observeEvent(input$cerca_terme, {
    terme <- trimws(input$cerca_terme %||% "")
    if (nchar(terme) < 2) {
      shiny::showNotification(tx("cerca_curt"), type = "warning", duration = 3)
      return()
    }
    docs <- textos()
    if (length(docs) == 0) {
      shiny::showNotification(tx("cerca_sense_docs"), type = "warning", duration = 3)
      return()
    }
    paraula <- isTRUE(input$cerca_paraula)
    resultats <- cercar_documents(docs, terme, paraula)
    # Registre anònim: només el nombre d'aparicions, no el terme
    registrar("cerca", as.character(attr(resultats, "total")))
    estat(list(resultats = resultats, terme = terme, paraula = paraula))
  })

  output$resultats_cerca <- shiny::renderUI({
    e <- estat()
    if (is.null(e)) return(NULL)
    panell_resultats_cerca(e$resultats, e$terme, tx)
  })

  shiny::observeEvent(input$tancar_cerca, {
    estat(NULL)
    shinyjs::runjs("comentaNetejarCerca();")
  })

  shiny::observeEvent(input$anar_cerca, {
    e <- estat()
    shiny::req(e)
    i <- as.integer(input$anar_cerca)
    shiny::req(i >= 1, i <= nrow(e$resultats))
    r <- e$resultats[i, ]
    # El document pot haver estat substituït o tret després de la cerca
    if (!r$doc %in% names(textos())) return()
    if (!identical(r$doc, doc_actiu())) obrir_doc(r$doc)

    cerca <- list(doc = r$doc, tipus = r$tipus, terme = e$terme, k = r$k,
                  pagina = r$pagina, paraula = e$paraula)
    shinyjs::runjs(sprintf("comentaAnarCerca(%s);",
                           jsonlite::toJSON(cerca, auto_unbox = TRUE, na = "null")))
  })

  invisible(estat)
}
