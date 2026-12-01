# Components comuns de la barra lateral de les apps (pública, PDF i gràfics)
#
# Totes les apps fan servir la mateixa estructura: seccions numerades i
# plegables (<details>) en el mateix ordre, una secció d'informació plegada a
# dalt i la configuració de la IA (model, clau, idioma) en un sol component.

#' Estil i comportament de les seccions plegables de la barra lateral
#'
#' Inclou el CSS i un petit script: quan s'obre una secció, Shiny torna a
#' comprovar quines sortides són visibles (si no, les que hi ha a dins no es
#' dibuixarien fins a un altre esdeveniment).
#'
#' @return tagList per posar a tags$head
estil_lateral <- function() {
  shiny::tagList(
    shiny::tags$style(shiny::HTML("
      .seccio-lateral {
        margin-bottom: 10px;
        border-radius: 8px;
        background: rgba(255, 255, 255, 0.08);
      }
      .seccio-lateral > summary {
        list-style: none;
        cursor: pointer;
        padding: 9px 10px;
        color: white;
        font-weight: 600;
        font-size: 13px;
        display: flex;
        align-items: center;
        gap: 8px;
        user-select: none;
      }
      .seccio-lateral > summary::-webkit-details-marker { display: none; }
      .seccio-lateral > summary::after {
        content: '\\25B8';
        margin-left: auto;
        transition: transform 0.15s;
        opacity: 0.8;
      }
      .seccio-lateral[open] > summary::after { transform: rotate(90deg); }
      .seccio-lateral > summary:hover { background: rgba(255, 255, 255, 0.08); border-radius: 8px; }
      .seccio-lateral .num-seccio {
        background: rgba(255, 255, 255, 0.25);
        border-radius: 50%;
        min-width: 20px;
        height: 20px;
        display: inline-flex;
        align-items: center;
        justify-content: center;
        font-size: 11px;
      }
      .seccio-lateral > .contingut-seccio { padding: 2px 10px 10px; }
      /* Subseccions (plantilles, configuracio IA, informacio) */
      .seccio-lateral.sub { background: rgba(0, 0, 0, 0.12); margin: 6px 0; }
      .seccio-lateral.sub > summary { font-size: 12px; font-weight: 500; padding: 6px 8px; }
      .seccio-lateral.info > summary { font-weight: 500; }
      /* Boto d'estat de la IA (obre la finestra de configuracio) */
      .boto-ia {
        display: block; width: 100%; text-align: left; margin-bottom: 12px;
        background: rgba(255, 255, 255, 0.15); color: white; border: none;
        border-radius: 8px; padding: 8px 10px; font-size: 12px;
      }
      .boto-ia:hover { background: rgba(255, 255, 255, 0.25); color: white; }
      /* Finestra de configuracio (fons blanc: estil normal de Bootstrap) */
      .modal-config-ia label { color: #2c3e50 !important; font-weight: 500; }
      .modal-config-ia .enllac-clau { font-size: 11px; display: block; margin: -8px 0 10px; }
      .modal-config-ia .estat-models { font-size: 11px; margin: -8px 0 10px; }
      .modal-config-ia h6 { margin-top: 14px; color: #6c757d; font-size: 12px; text-transform: uppercase; }
      .ajuda-lateral {
        color: rgba(255, 255, 255, 0.85);
        font-size: 11px;
        line-height: 1.4;
        margin-bottom: 8px;
      }
    ")),
    shiny::tags$script(shiny::HTML("
      // En obrir la finestra de configuracio, que Shiny dibuixi les sortides de dins
      $(document).on('shown.bs.modal', '.modal-config-ia', function() {
        $(this).trigger('shown.sendOutputHiddenState');
      });
      document.addEventListener('toggle', function(e) {
        if (e.target.classList && e.target.classList.contains('seccio-lateral') && window.jQuery) {
          jQuery(e.target).trigger('shown.sendOutputHiddenState');
        }
      }, true);
    "))
  )
}

#' Secció plegable de la barra lateral
#'
#' @param num Número del pas (o NULL per a seccions sense número)
#' @param titol Títol de la secció
#' @param ... Contingut
#' @param obert Si comença oberta
#' @param classe Classe addicional ("sub" per a subseccions, "info")
#' @return tag details
seccio_lateral <- function(num, titol, ..., obert = TRUE, classe = NULL) {
  shiny::tags$details(
    class = paste(c("seccio-lateral", classe), collapse = " "),
    open = if (obert) NA else NULL,
    shiny::tags$summary(
      if (!is.null(num)) shiny::tags$span(class = "num-seccio", num),
      titol
    ),
    shiny::tags$div(class = "contingut-seccio", ...)
  )
}

#' Botó d'estat de la IA per a la barra lateral
#'
#' Mostra el proveïdor i el model configurats (o un avís si falta alguna cosa)
#' i obre la finestra de configuració (ui_config_ia()).
#'
#' @param sufix Sufix dels identificadors (el mateix que a ui_config_ia())
#' @return tag button
boto_config_ia <- function(sufix = "") {
  shiny::tags$button(
    type = "button", class = "btn boto-ia",
    `data-toggle` = "modal", `data-target` = paste0("#modal_ia", sufix),
    shiny::uiOutput(paste0("ia_xip", sufix), inline = TRUE)
  )
}

#' Finestra de configuració (IA i preferències)
#'
#' Proveïdor (Gemini, Claude, ChatGPT, serveis compatibles amb OpenAI o Ollama
#' local), model, clau de l'API de l'usuari, idioma de resposta i, si cal,
#' preferències de l'app (`extres`). És una finestra de Bootstrap que sempre
#' és a la pàgina (amagada): en tancar-la no es perd res. Les claus són camps
#' de contrasenya i només viuen a la sessió. S'obre amb boto_config_ia().
#'
#' @param tx Funció de traducció (clau, ...)
#' @param idioma Idioma de la interfície (per triar l'idioma de resposta)
#' @param sufix Sufix dels identificadors dels inputs (p. ex. "_pub")
#' @param amb_idioma Incloure el selector d'idioma de resposta
#' @param amb_max_paraules Incloure el límit de paraules
#' @param extres Altres preferències de l'app (nom d'usuari, etc.)
#' @return tag div (modal)
ui_config_ia <- function(tx, idioma, sufix = "", amb_idioma = TRUE, amb_max_paraules = TRUE,
                         extres = NULL) {
  id <- function(nom) paste0(nom, sufix)
  si_proveidor <- function(proveidors, ...) {
    condicio <- paste(sprintf("input.%s == '%s'", id("ia_model"), proveidors), collapse = " || ")
    shiny::conditionalPanel(condition = condicio, ...)
  }
  enllac_clau <- function(url) {
    shiny::tags$a(href = url, target = "_blank", class = "enllac-clau", tx("ia_obtenir_clau"))
  }
  camp_clau <- function(nom, placeholder) {
    shiny::passwordInput(id(nom), tx("ia_clau_api"), placeholder = placeholder, width = "100%")
  }
  # Els models es carreguen sols en escriure la clau; l'enllaç els torna a carregar
  boto_models <- function() {
    shiny::tags$div(
      class = "estat-models",
      shiny::uiOutput(id("estat_models"), inline = TRUE),
      shiny::actionLink(id("carregar_models"), tx("ia_carregar_models"), style = "margin-left: 4px;")
    )
  }

  cos <- shiny::tagList(
    shiny::selectInput(id("ia_model"), tx("ia_model"),
                       choices = stats::setNames(
                         c("", "gemini", "claude", "openai", "compatible", "ollama"),
                         c(tx("ia_selecciona"), "Gemini (Google)", "Claude (Anthropic)",
                           "ChatGPT (OpenAI)", "Groq / OpenRouter / Mistral / DeepSeek / Grok",
                           tx("ia_ollama_local"))
                       ),
                       selectize = FALSE, width = "100%"),

    # Gemini: models gratuïts; "Automàtic" els prova per ordre si un està saturat
    si_proveidor("gemini",
      camp_clau("gemini_api_key", "AIza..."),
      enllac_clau("https://aistudio.google.com/app/apikey"),
      shiny::selectInput(id("gemini_model"), tx("ia_model_gemini"),
                         choices = c(stats::setNames(list("auto"), tx("ia_automatic")), GEMINI_MODELS_GRATUITS),
                         selected = "auto", selectize = FALSE, width = "100%")
    ),

    # Claude
    si_proveidor("claude",
      camp_clau("claude_api_key", "sk-ant-..."),
      enllac_clau("https://platform.claude.com"),
      shiny::selectInput(id("claude_model"), tx("ia_model_prov"),
                         choices = CLAUDE_MODELS, selected = "claude-opus-5-5",
                         selectize = FALSE, width = "100%")
    ),

    # ChatGPT (OpenAI)
    si_proveidor("openai",
      camp_clau("openai_api_key", "sk-..."),
      enllac_clau("https://platform.openai.com/api-keys"),
      shiny::selectizeInput(id("openai_model"), tx("ia_model_prov"),
                            choices = c("gpt-5-mini", "gpt-5", "gpt-5-nano"),
                            options = list(create = TRUE), width = "100%"),
      boto_models()
    ),

    # Serveis compatibles amb OpenAI
    si_proveidor("compatible",
      shiny::selectInput(id("compat_servei"), tx("ia_servei"),
                         choices = c(SERVEIS_COMPATIBLES, stats::setNames("altre", tx("ia_altre_servei"))),
                         selectize = FALSE, width = "100%"),
      shiny::conditionalPanel(
        condition = sprintf("input.%s == 'altre'", id("compat_servei")),
        shiny::textInput(id("compat_url"), tx("ia_url_base"), placeholder = "https://.../v1", width = "100%")
      ),
      camp_clau("compat_api_key", "..."),
      shiny::selectizeInput(id("compat_model"), tx("ia_model_prov"), choices = NULL,
                            options = list(create = TRUE, placeholder = tx("ia_model_ph")), width = "100%"),
      boto_models()
    ),

    # Ollama (al servidor)
    si_proveidor("ollama", shiny::uiOutput(id("ollama_model_selector"))),

    # Estat de la configuració i avís de privacitat
    shiny::uiOutput(id("ia_status_text")),
    si_proveidor(c("gemini", "claude", "openai", "compatible"),
      shiny::tags$div(class = "text-muted", style = "font-size: 11px; margin-bottom: 6px;", tx("ia_avis_nuvol"))
    ),

    if (amb_idioma || amb_max_paraules || !is.null(extres)) shiny::tags$h6(tx("ia_preferencies")),
    if (amb_idioma) {
      # Per defecte, la IA respon en l'idioma de la interfície
      shiny::selectInput(id("ia_idioma"), tx("ia_idioma"),
                         choices = NOMS_IDIOMA_IA, selected = IDIOMA_IA[[idioma]],
                         selectize = FALSE, width = "100%")
    },
    if (amb_max_paraules) {
      shiny::numericInput("ia_max_paraules", tx("ia_max_paraules"), value = 200, min = 1, max = 1000,
                          width = "100%")
    },
    extres
  )

  shiny::tags$div(
    class = "modal fade modal-config-ia", id = id("modal_ia"), tabindex = "-1", role = "dialog",
    shiny::tags$div(
      class = "modal-dialog modal-dialog-scrollable", role = "document",
      shiny::tags$div(
        class = "modal-content",
        shiny::tags$div(
          class = "modal-header",
          shiny::tags$h5(class = "modal-title", tx("ia_config")),
          shiny::tags$button(type = "button", class = "close", `data-dismiss` = "modal",
                             `aria-label` = "Close", shiny::HTML("&times;"))
        ),
        shiny::tags$div(class = "modal-body", cos),
        shiny::tags$div(
          class = "modal-footer",
          shiny::tags$button(type = "button", class = "btn btn-primary", `data-dismiss` = "modal",
                             tx("ia_fet"))
        )
      )
    )
  )
}

#' Desplegable de plantilles d'instrucció per a la IA
#'
#' En triar-ne una, el servidor omple el camp d'instrucció (servidor_plantilles()).
#'
#' @param tx Funció de traducció (clau, ...)
#' @param id_select Identificador del desplegable
#' @return selectInput
ui_plantilles <- function(tx, id_select = "plantilla_ia") {
  noms <- names(llegir_i18n("plantilles_ia")$ca)
  shiny::selectInput(id_select, NULL,
                     choices = c(stats::setNames("", tx("ia_prompts")),
                                 stats::setNames(noms, vapply(paste0("pl_", noms), tx, character(1)))),
                     selectize = FALSE, width = "100%")
}

#' Servidor del desplegable de plantilles
#'
#' @param input Input de la sessió
#' @param session Sessió de Shiny
#' @param idioma Reactive amb l'idioma de la interfície
#' @param id_select Identificador del desplegable
#' @param id_instruccio Identificador del camp d'instrucció que s'omple
servidor_plantilles <- function(input, session, idioma, id_select = "plantilla_ia",
                                id_instruccio = "ia_instruccio") {
  shiny::observeEvent(input[[id_select]], {
    triada <- input[[id_select]]
    if (is.null(triada) || triada == "") return()
    shiny::updateTextAreaInput(session, id_instruccio, value = plantilles_ia(idioma())[[triada]])
    # Tornar a "Plantilles" perquè es pugui triar la mateixa una altra vegada
    shiny::updateSelectInput(session, id_select, selected = "")
  })
}

#' Servidor de la configuració de la IA
#'
#' Dibuixa el selector de models d'Ollama i l'estat de la configuració, carrega
#' la llista de models dels serveis compatibles amb OpenAI i retorna la funció
#' que valida la configuració abans de cada crida.
#'
#' @param input,output Objectes de la sessió Shiny
#' @param tx Funció de traducció (clau, ...)
#' @param sufix Sufix dels identificadors (el mateix que a ui_config_ia())
#' @param ollama Si Ollama és disponible al servidor
#' @param session Sessió de Shiny
#' @return Funció sense arguments que retorna list(proveidor, model, nom, clau,
#'   url_base) o s'atura amb un missatge traduït si falta alguna cosa
servidor_config_ia <- function(input, output, tx, sufix = "", ollama = ollama_disponible(),
                               session = shiny::getDefaultReactiveDomain()) {
  id <- function(nom) paste0(nom, sufix)
  noms <- c(gemini = "Gemini", claude = "Claude", openai = "ChatGPT", compatible = "API", ollama = "Ollama")
  camp_clau <- c(gemini = "gemini_api_key", claude = "claude_api_key",
                 openai = "openai_api_key", compatible = "compat_api_key")

  # URL base del servei compatible triat
  url_compatible <- function() {
    servei <- input[[id("compat_servei")]] %||% ""
    if (servei == "altre") trimws(input[[id("compat_url")]] %||% "") else servei
  }

  output[[id("ollama_model_selector")]] <- shiny::renderUI({
    estil <- "font-size: 12px; padding: 5px;"
    if (!ollama) return(shiny::tags$div(style = estil, tx("ia_ollama_no")))
    models <- ollama_llistar_models()
    if (length(models) == 0) return(shiny::tags$div(style = estil, tx("ia_sense_models")))
    shiny::selectInput(id("ollama_model"), tx("ia_model_ollama"),
                       choices = stats::setNames(models, models),
                       selected = ollama_model_recomanat(), selectize = FALSE)
  })

  # Botó d'estat de la barra lateral: proveïdor i model, o avís
  output[[id("ia_xip")]] <- shiny::renderUI({
    proveidor <- input[[id("ia_model")]] %||% ""
    if (proveidor == "") return(shiny::HTML(paste("\u2699\ufe0f", tx("ia_xip_cap"))))
    model <- switch(proveidor,
      gemini = input[[id("gemini_model")]] %||% "auto",
      claude = input[[id("claude_model")]],
      openai = input[[id("openai_model")]],
      compatible = input[[id("compat_model")]],
      ollama = input[[id("ollama_model")]]
    ) %||% ""
    if (nchar(model) > 24) model <- paste0(substr(model, 1, 23), "\u2026")
    configurat <- proveidor == "ollama" || nzchar(input[[id(camp_clau[[proveidor]])]] %||% "")
    shiny::HTML(paste0("\u2699\ufe0f ", tx("ia_xip"), " ", noms[[proveidor]],
                       if (nzchar(model)) paste0(" \u00b7 ", model) else "",
                       if (configurat) " \u2705" else " \u26a0\ufe0f"))
  })

  output[[id("ia_status_text")]] <- shiny::renderUI({
    proveidor <- input[[id("ia_model")]]
    estil <- function(color) paste0("color: ", color, "; font-size: 12px; margin: 4px 0 6px;")
    if (is.null(proveidor) || proveidor == "") {
      return(shiny::tags$div(style = estil("#b45309"), tx("ia_sel_model")))
    }
    if (proveidor == "ollama") {
      if (ollama) return(shiny::tags$div(style = estil("#15803d"), tx("ia_ollama_ok")))
      return(shiny::tags$div(style = estil("#b45309"), tx("ia_ollama_no")))
    }
    if (!nzchar(input[[id(camp_clau[[proveidor]])]] %||% "")) {
      return(shiny::tags$div(style = estil("#b45309"), tx("ia_falta_clau", proveidor = noms[[proveidor]])))
    }
    shiny::tags$div(style = estil("#15803d"), tx("ia_clau_ok", proveidor = noms[[proveidor]]))
  })

  # Carregar els models del servei (OpenAI o compatible) amb la clau de l'usuari.
  # Es fa sol quan canvien el proveïdor, el servei o la clau (quan s'acaba
  # d'escriure) i també amb l'enllaç "Carregar els models".
  estat_models <- shiny::reactiveVal(NULL)
  output[[id("estat_models")]] <- shiny::renderUI({
    e <- estat_models()
    if (is.null(e)) return(NULL)
    shiny::tags$span(style = paste0("color: ", if (e$ok) "#15803d" else "#b45309", ";"), e$text)
  })

  carregar_models <- function() {
    proveidor <- input[[id("ia_model")]] %||% ""
    if (!proveidor %in% c("openai", "compatible")) return()
    clau <- trimws(input[[id(camp_clau[[proveidor]])]] %||% "")
    if (clau == "") {
      estat_models(list(ok = FALSE, text = tx("ia_falta_clau", proveidor = noms[[proveidor]])))
      return()
    }
    url_base <- if (proveidor == "openai") OPENAI_URL_BASE else url_compatible()
    if (!nzchar(url_base)) return()
    tryCatch({
      models <- llistar_models_openai(clau, url_base)
      # OpenAI també llista models d'imatge, àudio, embeddings...: només els de xat
      if (proveidor == "openai") models <- models[grepl("^(gpt|o[0-9]|chatgpt)", models)]
      # OpenRouter: primer els gratuïts (acaben en ":free")
      models <- c(models[grepl(":free$", models)], models[!grepl(":free$", models)])
      camp_model <- if (proveidor == "openai") "openai_model" else "compat_model"
      actual <- input[[id(camp_model)]] %||% ""
      shiny::updateSelectizeInput(session, id(camp_model), choices = models,
                                  selected = if (actual %in% models) actual else models[1],
                                  options = list(create = TRUE))
      estat_models(list(ok = TRUE, text = tx("ia_models_carregats", n = length(models))))
    }, error = function(e) {
      estat_models(list(ok = FALSE, text = conditionMessage(e)))
    })
  }

  disparador_models <- shiny::debounce(shiny::reactive(list(
    input[[id("ia_model")]], input[[id("compat_servei")]], input[[id("compat_url")]],
    input[[id("openai_api_key")]], input[[id("compat_api_key")]]
  )), 1000)
  shiny::observeEvent(disparador_models(), {
    estat_models(NULL)
    carregar_models()
  }, ignoreInit = TRUE)
  shiny::observeEvent(input[[id("carregar_models")]], carregar_models())

  # Si falta configuració, s'obre la finestra perquè es pugui completar
  aturar <- function(missatge) {
    shinyjs::runjs(sprintf("$('#%s').modal('show');", id("modal_ia")))
    stop(missatge, call. = FALSE)
  }

  function() {
    stop <- aturar
    proveidor <- input[[id("ia_model")]]
    if (is.null(proveidor) || proveidor == "") stop(tx("err_sel_model"))

    if (proveidor == "ollama") {
      if (!ollama) stop(tx("err_ollama_no"))
      model <- input[[id("ollama_model")]]
      if (is.null(model) || model == "") stop(tx("err_sel_ollama"))
      return(list(proveidor = "ollama", model = model, nom = model))
    }

    # Proveïdors al núvol: clau de l'usuari (no es desa enlloc, només a la sessió)
    clau <- trimws(input[[id(camp_clau[[proveidor]])]] %||% "")
    if (clau == "") stop(tx("err_falta_clau", proveidor = noms[[proveidor]]))
    model <- switch(proveidor,
      gemini = input[[id("gemini_model")]] %||% "auto",
      claude = input[[id("claude_model")]] %||% "claude-opus-5-5",
      openai = input[[id("openai_model")]] %||% "",
      compatible = input[[id("compat_model")]] %||% ""
    )
    if (model == "") stop(tx("err_sel_model_prov"))
    url_base <- if (proveidor == "compatible") url_compatible() else NULL
    if (proveidor == "compatible" && !nzchar(url_base %||% "")) stop(tx("err_falta_url"))
    list(proveidor = proveidor, model = model, nom = noms[[proveidor]], clau = clau, url_base = url_base)
  }
}

# Idiomes de resposta de la IA (nom de cada idioma en la seva llengua)
NOMS_IDIOMA_IA <- c("Catal\u{00e0}" = "catala", "Espa\u{00f1}ol" = "espanyol", "English" = "angles")

# Bases de dades per a la cerca ràpida d'un text (botons de la barra lateral)
#   grup: principals (sempre visibles) o el grup de "Més bases de dades"
#   url: plantilla; {q} = text codificat, {lang} = idioma de la interfície
BASES_DADES <- list(
  list(nom = "PubMed", icona = "\U0001F4DA", grup = "principals",
       url = "https://pubmed.ncbi.nlm.nih.gov/?term={q}"),
  list(nom = "NCBI Gene", icona = "\U0001F9EC", grup = "principals",
       url = "https://www.ncbi.nlm.nih.gov/gene/?term={q}"),
  list(nom = "UniProt", icona = "\U0001F52C", grup = "principals",
       url = "https://www.uniprot.org/uniprotkb?query={q}"),
  list(nom = "Wikipedia", icona = "\U0001F4D6", grup = "principals",
       url = "https://{lang}.wikipedia.org/w/index.php?search={q}"),
  # Literatura
  list(nom = "Europe PMC", grup = "bd_literatura", url = "https://europepmc.org/search?query={q}"),
  list(nom = "Google Scholar", grup = "bd_literatura", url = "https://scholar.google.com/scholar?q={q}"),
  list(nom = "MeSH", grup = "bd_literatura", url = "https://www.ncbi.nlm.nih.gov/mesh/?term={q}"),
  # Gens i proteïnes
  list(nom = "Ensembl", grup = "bd_gens", url = "https://www.ensembl.org/Multi/Search/Results?q={q}"),
  list(nom = "GeneCards", grup = "bd_gens", url = "https://www.genecards.org/Search/Keyword?queryString={q}"),
  list(nom = "Protein Atlas", grup = "bd_gens", url = "https://www.proteinatlas.org/search/{q}"),
  # Variants i malalties
  list(nom = "ClinVar", grup = "bd_variants", url = "https://www.ncbi.nlm.nih.gov/clinvar/?term={q}"),
  list(nom = "dbSNP", grup = "bd_variants", url = "https://www.ncbi.nlm.nih.gov/snp/?term={q}"),
  list(nom = "OMIM", grup = "bd_variants", url = "https://www.omim.org/search?search={q}"),
  # Fàrmacs i assaigs clínics
  list(nom = "PubChem", grup = "bd_farmacs", url = "https://pubchem.ncbi.nlm.nih.gov/#query={q}"),
  list(nom = "ClinicalTrials.gov", grup = "bd_farmacs", url = "https://clinicaltrials.gov/search?term={q}")
)

#' Botons de cerca ràpida en bases de dades
#'
#' Cada botó obre la base de dades en una pestanya nova amb el text del camp
#' indicat. S'obre des del navegador en el moment del clic (si s'obrís des del
#' servidor, el navegador ho bloquejaria com a finestra emergent). A l'app
#' HTML, el camp s'omple sol amb el text que se selecciona al document.
#'
#' @param tx Funció de traducció (clau, ...)
#' @param idioma Idioma de la interfície (per a la Wikipedia)
#' @param camp Id del camp de text d'on es llegeix el que es busca
#' @return tagList
ui_bases_dades <- function(tx, idioma, camp) {
  boto <- function(base) {
    url <- gsub("{lang}", idioma, base$url, fixed = TRUE)
    shiny::tags$button(
      type = "button", class = "btn btn-info btn-xs boto-base-dades",
      `data-url` = url, `data-camp` = camp, title = base$nom,
      style = if (is.null(base$icona)) "font-size: 10px; padding: 2px 8px; margin: 0 4px 4px 0;"
              else "font-size: 15px; padding: 1px 7px; margin: 0 4px 4px 0;",
      # Les principals, només amb la icona (el nom surt en passar-hi el ratolí)
      base$icona %||% base$nom
    )
  }
  grups <- vapply(BASES_DADES, function(b) b$grup, character(1))
  altres <- setdiff(unique(grups), "principals")

  shiny::tagList(
    shiny::tags$div(lapply(BASES_DADES[grups == "principals"], boto)),
    seccio_lateral(
      NULL, tx("bd_mes"), obert = FALSE, classe = "sub",
      lapply(altres, function(g) shiny::tags$div(
        style = "margin-bottom: 4px;",
        shiny::tags$div(style = "color: rgba(255,255,255,0.8); font-size: 10px; margin-bottom: 2px;", tx(g)),
        lapply(BASES_DADES[grups == g], boto)
      ))
    ),
    shiny::tags$script(shiny::HTML("
      $(document).off('click.basesDades').on('click.basesDades', '.boto-base-dades', function() {
        var camp = document.getElementById(this.dataset.camp);
        var text = camp ? camp.value.replace(/\\s+/g, ' ').trim() : '';
        if (!text) {
          var i18n = window.COMENTA_I18N || {};
          alert(i18n.p_escriu_cerca || 'Write some text to search');
          return;
        }
        window.open(this.dataset.url.replace('{q}', encodeURIComponent(text)), '_blank', 'noopener');
      });
    "))
  )
}
