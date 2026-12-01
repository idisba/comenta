library(Comenta)
library(shiny)
library(bs4Dash)
library(jsonlite)
library(httr)
library(shinyjs)
library(reticulate)

# ============================================================
# Comenta PDF (PyMuPDF) - Anotacions permanents
# Multilingüe (CA/ES/EN), diversos PDFs per sessió, IA amb
# instruccions lliures i registre d'ús anònim
# ============================================================

# Desactivar virtualenv (compatibilitat Shiny Server)
Sys.unsetenv("VIRTUAL_ENV")
Sys.unsetenv("PYTHONHOME")

# Configurar Python
python_configurat <- FALSE
missatge_error <- NULL
python_path <- NULL

tryCatch({
  # Prioritzar virtualenv amb PyMuPDF instal·lat
  python_paths <- c(
    "/home/josep/.virtualenvs/r-reticulate/bin/python3",
    "/usr/bin/python3",
    "/usr/local/bin/python3",
    Sys.which("python3")
  )

  for (path in python_paths) {
    if (path != "" && file.exists(path)) {
      python_path <- path
      break
    }
  }

  if (is.null(python_path)) {
    stop("No s'ha trobat Python3")
  }

  use_python(python_path, required = TRUE)

  if (!py_module_available("fitz")) {
    stop("PyMuPDF no instal·lat. Executa: pip3 install PyMuPDF")
  }

  python_configurat <- TRUE

}, error = function(e) {
  missatge_error <<- e$message
})

# Estil comú dels enllaços de plantilles IA
ESTIL_PLANTILLA <- "color: white; font-size: 11px; white-space: nowrap;"

# ============================================================
# UI (funció de l'idioma: ca, es, en)
# ============================================================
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
          tx("p_subtitol")
        )
      )
    )
  ),
  sidebar = dashboardSidebar(
    tags$div(style = "padding: 20px 15px;",
      selector_idioma(idioma),

      # Funcionalitats
      tags$div(
        style = "background: rgba(76, 175, 80, 0.15); padding: 12px; border-radius: 6px; border-left: 4px solid #4CAF50; margin-bottom: 15px;",
        tags$div(style = "color: white; font-size: 12px; font-weight: 600; margin-bottom: 6px;", tx("p_func_titol")),
        tags$div(style = "color: rgba(255,255,255,0.9); font-size: 10px; line-height: 1.4;",
          HTML(tx("p_func_text"))
        )
      ),

      # Nom usuari
      textInput("nom_usuari", tx("nom_usuari")),

      hr(),

      # Pujar PDFs (un o diversos)
      tags$div(style = "margin-bottom: 10px;",
        tags$label(style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 5px; display: block;", tx("p_puja")),
        fileInput("pujar_pdf", NULL, accept = c("application/pdf", ".pdf"),
                  multiple = TRUE,
                  buttonLabel = tx("p_puja_boto"),
                  placeholder = tx("puja_cap")),
        tags$div(
          style = "color: rgba(255,255,255,0.8); font-size: 10px; margin-top: -10px; padding: 5px 0;",
          tx("p_puja_consell")
        )
      ),

      # Cerca en tots els PDFs carregats
      ui_cerca(tx),

      hr(),

      # Anotació
      tags$label(style = "color: white; font-weight: 500; font-size: 13px;", tx("p_nova")),

      tags$div(style = "position: relative;",
        textAreaInput("text_buscar", tx("p_text_buscar"),
                     height = "70px",
                     placeholder = tx("p_text_buscar_ph")),

        # Botons de cerca ràpida
        tags$div(style = "margin-top: -10px; margin-bottom: 10px;",
          actionButton("cerca_pubmed", "📚 PubMed",
                      class = "btn-info btn-xs",
                      style = "font-size: 10px; padding: 2px 8px; margin-right: 5px;"),
          actionButton("cerca_ncbi_gene", "🧬 NCBI Gene",
                      class = "btn-info btn-xs",
                      style = "font-size: 10px; padding: 2px 8px; margin-right: 5px;"),
          actionButton("cerca_uniprot", "🔬 UniProt",
                      class = "btn-info btn-xs",
                      style = "font-size: 10px; padding: 2px 8px;")
        )
      ),

      textAreaInput("comentari", tx("p_comentari"),
                   height = "70px",
                   placeholder = tx("p_comentari_ph")),

      # === Secció IA (instruccions lliures, igual que l'app pública) ===
      tags$div(
        style = "background: rgba(156, 39, 176, 0.2); padding: 12px; border-radius: 8px; margin-bottom: 15px; border-left: 4px solid #9c27b0;",
        tags$div(
          style = "display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px;",
          tags$label(style = "color: white; font-weight: 600; font-size: 13px; margin: 0;", tx("ia_titol")),
          actionButton("toggle_ia_config", "⚙️", class = "btn-xs",
                      style = "background: rgba(255,255,255,0.3); border: none; color: white; padding: 4px 8px; border-radius: 4px;")
        ),
        conditionalPanel(
          condition = "input.toggle_ia_config % 2 == 1",
          selectInput("ia_model", tx("ia_model"),
                     choices = setNames(c("", "gemini", "ollama"),
                                        c(tx("ia_selecciona"), "Gemini Flash (Google)", "Ollama Local")),
                     selectize = FALSE),
          conditionalPanel(
            condition = "input.ia_model == 'ollama'",
            uiOutput("ollama_model_selector")
          ),
          conditionalPanel(
            condition = "input.ia_model == 'gemini'",
            # Models gratuïts; "Automàtic" prova'ls per ordre si un està saturat
            selectInput("gemini_model", tx("ia_model_gemini"),
                       choices = c(setNames(list("auto"), tx("ia_automatic")), GEMINI_MODELS_GRATUITS),
                       selected = "auto",
                       selectize = FALSE),
            textInput("gemini_api_key", "API Key:", placeholder = "AIzaSy...", value = ""),
            tags$a(href = "https://makersuite.google.com/app/apikey", target = "_blank",
                  style = "color: white; font-size: 9px; text-decoration: underline;",
                  tx("ia_obtenir_key"))
          ),
          # Per defecte, la IA respon en l'idioma de la interfície
          selectInput("ia_idioma", tx("ia_idioma"),
                     choices = c("Català" = "catala", "Español" = "espanyol", "English" = "angles"),
                     selected = IDIOMA_IA[[idioma]],
                     selectize = FALSE),
          numericInput("ia_max_paraules", tx("ia_max_paraules"), value = 200, min = 1, max = 1000),
          uiOutput("ia_status_text")
        ),
        # Avís de privacitat segons el model
        conditionalPanel(
          condition = "input.ia_model == 'gemini'",
          tags$div(style = "color: #ffc107; font-size: 9px; margin-bottom: 6px;", tx("ia_avis_gemini"))
        ),
        textAreaInput("ia_instruccio", tx("ia_instruccio"),
                     placeholder = tx("ia_instruccio_ph"),
                     rows = 3),
        # Plantilles: només omplen el camp d'instrucció (editable)
        box(
          background = "info",
          width = 12,
          title = tx("ia_prompts"),
          div(
            style = "display: flex; flex-wrap: wrap; gap: 10px 14px; align-items: center;",
            actionLink("plantilla_consulta", tx("pl_consulta"), style = ESTIL_PLANTILLA),
            actionLink("plantilla_resumir", tx("pl_resumir"), style = ESTIL_PLANTILLA),
            actionLink("plantilla_interpretar", tx("pl_interpretar"), style = ESTIL_PLANTILLA),
            actionLink("plantilla_analitzar", tx("pl_analitzar"), style = ESTIL_PLANTILLA),
            actionLink("plantilla_recomanar", tx("pl_recomanar"), style = ESTIL_PLANTILLA)
          )
        ),
        checkboxInput("ia_anotar", tx("ia_anotar"), value = TRUE),
        tags$div(style = "display: flex; gap: 5px; margin-top: 5px;",
          actionButton("executar_ia", tx("ia_executar"),
                      class = "btn-success btn-sm",
                      style = "width: 100%; font-weight: 600; font-size: 11px;"),
          actionButton("traduir_ia", tx("ia_traduir"),
                      class = "btn-info btn-sm",
                      style = "width: 100%; font-weight: 600; font-size: 11px;")),
        tags$div(id = "resultat_ia",
                style = "margin-top: 10px; padding: 8px; background: rgba(255,255,255,0.95); border-radius: 6px; display: none; color: #2c3e50; font-size: 11px;")
      ),

      actionButton("afegir", tx("p_afegir"),
                  class = "btn-primary",
                  style = "width: 100%; margin-bottom: 10px;"),

      actionButton("generar_pdf", tx("p_generar"),
                  class = "btn-success",
                  style = "width: 100%; font-weight: 600; margin-bottom: 8px;"),

      actionButton("netejar_llista", tx("p_netejar"),
                  class = "btn-warning btn-sm",
                  style = "width: 100%; font-size: 12px;"),

      hr(),

      # Descarregar
      uiOutput("botons_descarregar"),

      # Continuar anotant sobre el PDF anotat
      uiOutput("bloc_mes_anotacions"),

      br(),
      textOutput("status"),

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
          background: linear-gradient(180deg, #28a745 0%, #218838 100%) !important;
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

        .sidebar .btn-primary {
          background: #2196F3 !important;
          color: white !important;
          border: none;
          font-weight: 600;
          border-radius: 8px;
          padding: 10px 20px;
        }

        #status {
          color: #ffffff;
          background: rgba(255, 255, 255, 0.15);
          padding: 10px;
          border-radius: 8px;
          font-size: 11px;
          text-align: center;
        }

        .main-header {
          background: linear-gradient(135deg, #28a745 0%, #218838 100%) !important;
          box-shadow: 0 2px 10px rgba(40, 167, 69, 0.2);
        }

        .content-wrapper {
          background-color: #f5f6fa;
        }

        iframe, embed {
          border: 1px solid #e9ecef !important;
          border-radius: 8px !important;
          box-shadow: 0 2px 12px rgba(0, 0, 0, 0.06) !important;
        }

        /* Notificacions al lateral dret, més petites */
        .shiny-notification {
          position: fixed !important;
          top: 80px !important;
          right: 20px !important;
          left: auto !important;
          width: 350px !important;
          max-width: 350px !important;
          font-size: 13px !important;
          padding: 12px 16px !important;
          border-radius: 8px !important;
          box-shadow: 0 4px 12px rgba(0,0,0,0.15) !important;
          z-index: 9999 !important;
        }

        .shiny-notification-message {
          font-size: 13px !important;
          line-height: 1.4 !important;
        }

        .shiny-notification-error {
          background-color: #f8d7da !important;
          border-left: 4px solid #dc3545 !important;
        }

        .shiny-notification-warning {
          background-color: #fff3cd !important;
          border-left: 4px solid #ffc107 !important;
        }

        .shiny-notification-message-type {
          background-color: #d1ecf1 !important;
          border-left: 4px solid #17a2b8 !important;
        }
      ")),
      # Idioma de la sessió (input$idioma_ui)
      script_idioma(idioma),
      script_cerca()
    ),
    useShinyjs(),

    # Selector de PDF (quan n'hi ha més d'un)
    uiOutput("selector_documents"),
    uiOutput("resultats_cerca"),

    # Llista d'anotacions a processar
    box(
      width = 12,
      title = tx("p_box_llista"),
      status = "success",
      solidHeader = TRUE,
      collapsible = TRUE,
      uiOutput("llista_anotacions")
    ),

    # Anotacions ja afegides al PDF
    uiOutput("box_anotacions_pdf"),

    # Visor PDF
    tags$div(
      id = "pdf-viewer-container",
      style = "margin: 0 -15px; padding: 0;",
      box(
        width = 12,
        title = tx("p_box_visor"),
        status = "info",
        solidHeader = TRUE,
        collapsible = TRUE,

        tags$style(HTML("
          #pdf-viewer-container .box-body {
            padding: 0 !important;
          }
        ")),

        uiOutput("visor_pdf")
      )
    ),

    # Footer
    tags$div(
      style = "position: fixed; bottom: 0; left: 0; right: 0; background: rgba(255,255,255,0.95); padding: 10px; text-align: center; font-size: 11px; color: #666; border-top: 1px solid #dee2e6; z-index: 1000; backdrop-filter: blur(5px);",
      HTML('Comenta PDF v1.0.0 | <a href="https://pymupdf.readthedocs.io/" target="_blank" style="color: #28a745;">PyMuPDF</a> | IDISBA Bioinformàtica')
    )
  )
  )
}

# ============================================================
# SERVIDOR
# ============================================================
server <- function(input, output, session) {

  # --- Idioma ---
  # Idioma de la interfície (l'envia script_idioma() en connectar-se)
  idioma <- reactive(idioma_valid(input$idioma_ui))
  tx <- function(clau, ...) tr(clau, idioma(), ...)
  esc <- htmltools::htmlEscape
  nom_o_anonim <- function(nom) {
    if (!is.null(nom) && trimws(nom) != "") trimws(nom) else tx("anonim")
  }

  # --- Registre d'ús anònim (mateix registre que l'app pública, app = "pdf") ---
  id_sessio <- substr(session$token, 1, 8)
  reg <- function(esdeveniment, detall = "") {
    registrar_us(id_sessio, esdeveniment, detall, app = "pdf")
  }
  observeEvent(input$registre_info, {
    registrar_inici_sessio(session, info = input$registre_info, app = "pdf")
  }, once = TRUE)
  inici_sessio <- Sys.time()

  # Wrapper per cridar funcions Python
  call_py_func <- function(func_name, ...) {
    if (!is.null(py[[func_name]])) {
      return(py[[func_name]](...))
    } else {
      stop(paste("Funció Python", func_name, "no disponible"))
    }
  }

  # Disponibilitat dels proveïdors d'IA
  ia_gemini_disponible <- gemini_disponible()
  ia_ollama_disponible <- ollama_disponible()
  if (!ia_ollama_disponible) cat("⚠️ Ollama no disponible (opcional)\n")

  # Funció per detectar i enllaçar termes biomèdics (el text s'escapa abans)
  enriquir_text <- function(text) {
    if (is.null(text) || text == "") return(text)

    text_enriquit <- as.character(esc(text))

    # Detectar DOIs
    text_enriquit <- gsub(
      "(10\\.\\d{4,}/[^\\s]+)",
      "<a href='https://doi.org/\\1' target='_blank' style='color: #007bff;'>\\1</a>",
      text_enriquit, perl = TRUE
    )

    # Detectar PMIDs (PubMed IDs)
    text_enriquit <- gsub(
      "\\b(PMID:?\\s*(\\d{6,8}))\\b",
      "<a href='https://pubmed.ncbi.nlm.nih.gov/\\2/' target='_blank' style='color: #007bff;'>\\1</a>",
      text_enriquit,
      ignore.case = TRUE
    )

    # Detectar gens comuns (majúscules seguides de números). Ex: BRCA1, TP53, CD8
    text_enriquit <- gsub(
      "\\b([A-Z]{2,}[0-9]+[A-Z]*)\\b",
      "<a href='https://www.ncbi.nlm.nih.gov/gene/?term=\\1' target='_blank' style='color: #28a745;' title='NCBI Gene'>\\1 🧬</a>",
      text_enriquit
    )

    # Detectar números Entrez Gene
    text_enriquit <- gsub(
      "\\b(Gene ID:?\\s*(\\d{4,}))\\b",
      "<a href='https://www.ncbi.nlm.nih.gov/gene/\\2' target='_blank' style='color: #007bff;'>\\1</a>",
      text_enriquit,
      ignore.case = TRUE
    )

    # Detectar números UniProt
    text_enriquit <- gsub(
      "\\b([A-Z][0-9][A-Z0-9]{3}[0-9]|[OPQ][0-9][A-Z0-9]{3}[0-9])\\b",
      "<a href='https://www.uniprot.org/uniprotkb/\\1' target='_blank' style='color: #9c27b0;' title='UniProt'>\\1 🔬</a>",
      text_enriquit
    )

    text_enriquit
  }

  # --- Directoris de la sessió ---
  session_pdf_dir <- file.path(tempdir(), "shiny_pdf_viewer", session$token)
  dir_docs <- file.path(session_pdf_dir, "docs")         # PDFs pujats (o amb OCR)
  dir_anotats <- file.path(session_pdf_dir, "anotats")   # PDFs generats
  dir.create(dir_docs, recursive = TRUE, showWarnings = FALSE)
  dir.create(dir_anotats, recursive = TRUE, showWarnings = FALSE)

  # Ruta web pròpia de la sessió (si fos comuna, una sessió trepitjaria l'altra)
  ruta_web <- paste0("pdf_temp_", id_sessio)
  addResourcePath(ruta_web, session_pdf_dir)

  # Copiar script Python al directori temporal (té permisos d'escriptura)
  python_script <- system.file("python", "anotar_pdf.py", package = "Comenta")
  if (file.exists(python_script)) {
    file.copy(python_script, file.path(session_pdf_dir, "anotar_pdf.py"), overwrite = TRUE)
  } else {
    warning("⚠️ No s'ha trobat anotar_pdf.py al paquet")
  }

  # Netejar al tancar la sessió
  session$onSessionEnded(function() {
    reg("fi", round(as.numeric(difftime(Sys.time(), inici_sessio, units = "mins")), 1))
    try(removeResourcePath(ruta_web), silent = TRUE)
    if (dir.exists(session_pdf_dir)) {
      unlink(session_pdf_dir, recursive = TRUE)
    }
  })

  # Configurar www només si existeix
  if (dir.exists("www")) {
    addResourcePath("www", normalizePath("www"))
  }

  # --- Python: importar el mòdul d'anotació ---
  error_modul <- NULL
  if (python_configurat) {
    tryCatch({
      py_run_string(sprintf("
import sys
sys.path.insert(0, '%s')
from anotar_pdf import processar_anotacions_json, diagnosticar_pdf
      ", normalizePath(session_pdf_dir)))
    }, error = function(e) {
      cat("❌ Error carregant Python:", e$message, "\n")
      error_modul <<- e$message
    })
  }

  # Errors de Python: es mostren quan ja se sap l'idioma de la sessió
  observeEvent(input$idioma_ui, {
    if (!python_configurat) {
      showNotification(
        HTML(paste0(
          "<strong>", tx("p_err_python"), "</strong><br>",
          esc(missatge_error), "<br><br>",
          tx("p_solucio"), " <code>pip3 install PyMuPDF</code>"
        )),
        type = "error", duration = NULL
      )
    } else if (!is.null(error_modul)) {
      showNotification(
        HTML(paste0("<strong>", tx("p_err_modul"), "</strong><br>", esc(error_modul))),
        type = "error", duration = NULL
      )
    }
  }, once = TRUE)

  # ============================================================
  # ESTAT: diversos PDFs, cadascun amb les seves anotacions
  # ============================================================
  # documents()[[nom]] = list(
  #   path      = PDF d'entrada (original, amb OCR o acumulat),
  #   anotat    = PDF generat amb PyMuPDF (o NULL),
  #   versio    = comptador per refrescar el visor,
  #   notes_base = anotacions que ja porta el PDF d'entrada (si és un PDF anotat acumulat),
  #   notes      = anotacions pendents (llista de list(text, comentari, usuari)); es
  #                tornen a aplicar sobre el PDF d'entrada cada cop que es genera,
  #   notes_pdf  = totes les anotacions del PDF generat (notes_base + notes)
  # )
  documents <- reactiveVal(list())
  doc_actiu <- reactiveVal(NULL)
  ocr_pendent <- reactiveVal(character())  # PDFs escanejats pendents d'OCR

  doc_actual <- function() {
    nom <- doc_actiu()
    if (is.null(nom)) NULL else documents()[[nom]]
  }

  # Modificar camps d'un document
  actualitzar_doc <- function(nom, ...) {
    docs <- documents()
    canvis <- list(...)
    for (camp in names(canvis)) docs[[nom]][camp] <- list(canvis[[camp]])
    documents(docs)
  }

  # Anotacions pendents del document actiu
  notes_actuals <- function() doc_actual()$notes %||% list()

  # PDF anotat del document actiu (si existeix)
  anotat_actual <- function() {
    ruta <- doc_actual()$anotat
    if (!is.null(ruta) && file.exists(ruta)) ruta else NULL
  }

  # ============================================================
  # IA (instruccions lliures, plantilles, traducció)
  # ============================================================

  # Límit de paraules per a les respostes IA
  max_par <- function() {
    v <- input$ia_max_paraules
    if (is.null(v) || is.na(v) || v < 1) 200L else as.integer(v)
  }

  # Selector de models Ollama
  output$ollama_model_selector <- renderUI({
    if (ia_ollama_disponible) {
      models <- ollama_llistar_models()
      if (length(models) > 0) {
        selectInput("ollama_model", tx("ia_model_ollama"),
                   choices = setNames(models, models),
                   selected = ollama_model_recomanat(),
                   selectize = FALSE)
      } else {
        tags$div(style = "color: rgba(255,255,255,0.9); font-size: 10px; padding: 5px;", tx("ia_sense_models"))
      }
    } else {
      tags$div(style = "color: rgba(255,255,255,0.9); font-size: 10px; padding: 5px;", tx("ia_ollama_no"))
    }
  })

  # Estat de configuració IA
  output$ia_status_text <- renderUI({
    model <- input$ia_model
    estil <- function(color) paste0("color: ", color, "; font-size: 9px; margin-top: 8px;")

    if (is.null(model) || model == "") {
      return(tags$div(style = estil("rgba(255,255,255,0.85)"), tx("ia_sel_model")))
    }
    if (model == "gemini") {
      api_key <- input$gemini_api_key
      if (is.null(api_key) || api_key == "") {
        return(tags$div(style = estil("#ffc107"), tx("ia_falta_key")))
      }
      return(tags$div(style = estil("#4caf50"), tx("ia_gemini_ok")))
    }
    if (ia_ollama_disponible) {
      tags$div(style = estil("#4caf50"), tx("ia_ollama_ok"))
    } else {
      tags$div(style = estil("#ffc107"), tx("ia_ollama_no"))
    }
  })

  # Valida el model triat i prepara la clau. Retorna proveïdor, model i nom
  config_ia <- function() {
    proveidor <- input$ia_model
    if (is.null(proveidor) || proveidor == "") stop(tx("err_sel_model"))
    if (proveidor == "gemini") {
      api_key <- input$gemini_api_key
      if (is.null(api_key) || api_key == "") stop(tx("err_falta_key"))
      Sys.setenv(GEMINI_API_KEY = api_key)
      return(list(proveidor = "gemini", model = input$gemini_model %||% "auto", nom = "Gemini"))
    }
    if (!ia_ollama_disponible) stop(tx("err_ollama_no"))
    model <- input$ollama_model
    if (is.null(model) || model == "") stop(tx("err_sel_ollama"))
    list(proveidor = "ollama", model = model, nom = model)
  }

  # Notificar quin model ha respost; avisar si no és el que s'havia triat
  notificar_model <- function(cfg, resultat, accio = "") {
    usat <- attr(resultat, "model") %||% cfg$nom
    reg("ia", paste0(accio, " | ", cfg$proveidor, ":", usat))
    triat <- cfg$model %||% "auto"
    if (cfg$proveidor == "gemini" && triat != "auto" && triat != usat) {
      showNotification(tx("model_substitut", triat = triat, usat = usat), type = "warning", duration = 6)
    } else {
      showNotification(tx("fet_amb", model = usat), type = "message", duration = 4)
    }
  }

  # Capçalera de les anotacions generades amb IA (indica el model que ha respost)
  capcalera_ia <- function(resultat) {
    paste0(tx("capcalera_ia", model = attr(resultat, "model") %||% tx("model_desconegut")), "\n")
  }

  # Convertir un valor R en literal JS segur
  js_str <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE))

  # Mostrar resultat al requadre de la barra lateral
  mostrar_resultat_ia <- function(titol, resultat) {
    runjs(sprintf(
      "$('#resultat_ia').html('<strong>' + %s + '</strong><br><br>' + %s).show();",
      js_str(as.character(esc(titol))),
      js_str(gsub("\n", "<br>", as.character(esc(resultat))))
    ))
  }

  # Primeres paraules del text: identificador per buscar-lo al PDF
  text_identificador <- function(text, n = 8) {
    paraules <- strsplit(gsub("\\s+", " ", trimws(text)), " ")[[1]]
    paste(head(paraules, n), collapse = " ")
  }

  # Executar una crida IA sobre el "Text a buscar" (o sobre el text
  # seleccionat al visor, que arriba com a paràmetre)
  # text_obligatori: FALSE per a consultes (n'hi ha prou amb la instrucció)
  # anotar: FALSE quan la resposta no correspon a un text del PDF (consulta)
  executar_ia <- function(missatge, titol, crida, text_obligatori = TRUE, anotar = TRUE, accio = "",
                          text = input$text_buscar) {
    text <- trimws(text %||% "")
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

        if (anotar && text != "") {
          comentari <- paste0(capcalera_ia(resultat), resultat)
          ident <- text_identificador(text)
          if (isTRUE(input$ia_anotar) && afegir_nota(ident, comentari)) {
            updateTextAreaInput(session, "text_buscar", value = "")
            updateTextAreaInput(session, "comentari", value = "")
            showNotification(HTML(tx("p_ia_afegit")), type = "message", duration = 5)
          } else {
            # Sense anotació automàtica: deixar-ho al formulari per revisar-ho
            updateTextAreaInput(session, "text_buscar", value = ident)
            updateTextAreaInput(session, "comentari", value = comentari)
          }
        }
        notificar_model(cfg, resultat, accio)
      }, error = function(e) {
        reg("error_ia", paste0(accio, " | ", conditionMessage(e)))
        showNotification(
          HTML(paste0("<strong>", tx("err_ia"), "</strong><br>", gsub("\n", "<br>", esc(conditionMessage(e))))),
          type = "error", duration = 10
        )
      })
    })
  }

  # Plantilles: omplen el camp d'instrucció (l'usuari la pot editar)
  lapply(names(PLANTILLES_IA), function(nom) {
    observeEvent(input[[paste0("plantilla_", nom)]], {
      updateTextAreaInput(session, "ia_instruccio", value = plantilles_ia(idioma())[[nom]])
    })
  })

  # Executar: amb text + instrucció analitza el text (i l'anota);
  # amb només un dels dos camps (o la plantilla Consulta) fa una consulta lliure
  observeEvent(input$executar_ia, {
    instruccio <- trimws(input$ia_instruccio %||% "")
    text <- trimws(input$text_buscar %||% "")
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
                    idioma = input$ia_idioma %||% "catala",
                    max_paraules = max_par())
      },
      text_obligatori = FALSE,
      anotar = !consulta,
      accio = if (consulta) "consulta" else "analisi"
    )
  })

  # Traduir el text a buscar (sense límit de paraules)
  observeEvent(input$traduir_ia, {
    executar_ia(tx("prog_traduccio"), tx("titol_traduccio"), function(text, cfg) {
      traduir_ia(text, cfg$proveidor, cfg$model, idioma_desti = input$ia_idioma %||% "catala")
    }, accio = "traduccio")
  })

  # Text seleccionat al visor PDF (barreta flotant de pdf_selector.html)
  # accio: analitzar / resumir / traduir (IA directa), comentar o omplir
  observeEvent(input$seleccio_pdf, {
    sel <- input$seleccio_pdf
    text <- trimws(gsub("\\s+", " ", sel$text %||% ""))
    req(nchar(text) >= 2)
    accio <- sel$accio %||% "omplir"
    reg("seleccio", accio)

    # El text sempre va al formulari (per si es vol cercar o anotar a mà)
    updateTextAreaInput(session, "text_buscar", value = text)

    # Analitzar amb una instrucció: la del camp o, si és buit (o és la de
    # consulta), la plantilla d'interpretar
    analitzar_amb <- function(instruccio, missatge, accio_reg) {
      executar_ia(missatge, tx("titol_resposta"), function(text, cfg) {
        consulta_ia(text, instruccio, cfg$proveidor, cfg$model,
                    idioma = input$ia_idioma %||% "catala",
                    max_paraules = max_par())
      }, accio = accio_reg, text = text)
    }

    if (accio == "analitzar") {
      instruccio <- trimws(input$ia_instruccio %||% "")
      if (instruccio == "" || es_consulta(text, instruccio)) {
        instruccio <- plantilles_ia(idioma())$interpretar
      }
      analitzar_amb(instruccio, tx("prog_analisi"), "seleccio_analisi")
    } else if (accio == "resumir") {
      analitzar_amb(plantilles_ia(idioma())$resumir, tx("prog_resumir"), "seleccio_resum")
    } else if (accio == "traduir") {
      executar_ia(tx("prog_traduccio"), tx("titol_traduccio"), function(text, cfg) {
        traduir_ia(text, cfg$proveidor, cfg$model, idioma_desti = input$ia_idioma %||% "catala")
      }, accio = "seleccio_traduccio", text = text)
    } else if (accio == "comentar") {
      runjs("setTimeout(function() { $('#comentari').focus(); }, 300);")
    }
  })

  # ============================================================
  # PUJAR PDFs
  # ============================================================

  # Diagnosticar un PDF amb PyMuPDF (o diagnòstic bàsic si Python falla)
  diagnosticar <- function(ruta) {
    tryCatch(call_py_func("diagnosticar_pdf", ruta), error = function(e) {
      cat("⚠️ Error diagnosticant PDF:", e$message, "\n")
      list(valid = file.exists(ruta), error = e$message, pages = NA,
           encrypted = FALSE, has_text = TRUE)
    })
  }

  # Oferir OCR per als PDFs sense text
  oferir_ocr <- function(noms) {
    llista <- as.character(esc(paste(noms, collapse = ", ")))
    if (nzchar(Sys.which("ocrmypdf"))) {
      ocr_pendent(noms)
      showModal(modalDialog(
        title = tx("p_ocr_titol"),
        HTML(tx("p_ocr_text", noms = llista)),
        footer = tagList(
          actionButton("aplicar_ocr", tx("p_ocr_boto"), class = "btn-success"),
          modalButton(tx("cancelar"))
        ),
        size = "m",
        easyClose = FALSE
      ))
    } else {
      showNotification(HTML(tx("p_sense_text", noms = llista)), type = "warning", duration = 20)
    }
  }

  observeEvent(input$pujar_pdf, {
    req(input$pujar_pdf)
    fitxers <- input$pujar_pdf

    tryCatch({
      docs <- documents()
      carregats <- character()
      escanejats <- character()

      for (i in seq_len(nrow(fitxers))) {
        nom <- basename(fitxers$name[i])
        reg("document", "pdf")
        desti <- file.path(dir_docs, nom)
        file.copy(fitxers$datapath[i], desti, overwrite = TRUE)

        diag <- diagnosticar(desti)
        if (!isTRUE(diag$valid)) {
          showNotification(HTML(paste0(esc(tx("p_pdf_no_valid", nom = nom)), "<br>", esc(diag$error %||% ""))),
                           type = "error", duration = 10)
          next
        }
        if (isTRUE(diag$encrypted)) {
          showNotification(tx("p_pdf_protegit", nom = nom), type = "error", duration = 10)
          next
        }
        if (!isTRUE(diag$has_text)) escanejats <- c(escanejats, nom)

        # Substitució d'un PDF amb el mateix nom: es perden les seves anotacions
        n_velles <- length(docs[[nom]]$notes_base) + length(docs[[nom]]$notes)
        if (n_velles > 0) {
          showNotification(tx("doc_substituit", nom = nom, n = n_velles), type = "warning", duration = 6)
        }

        docs[[nom]] <- list(path = desti, anotat = NULL, versio = 0,
                            notes_base = list(), notes = list(), notes_pdf = list())
        carregats <- c(carregats, nom)

        if (nrow(fitxers) == 1) {
          msg <- tx("p_pdf_carregat", nom = nom, pagines = diag$pages %||% "?")
          if (isTRUE(diag$has_text)) msg <- paste0(msg, tx("p_text_ok"))
          showNotification(msg, type = "message", duration = 5)
        }
      }

      if (length(carregats) == 0) return()
      documents(docs)
      doc_actiu(carregats[1])
      if (length(carregats) > 1) {
        showNotification(tx("status_n_docs", n = length(carregats)), type = "message", duration = 5)
      }
      if (length(escanejats) > 0) oferir_ocr(escanejats)

    }, error = function(e) {
      showNotification(tx("status_error", missatge = e$message), type = "error", duration = 10)
    })
  })

  # Aplicar OCR als PDFs escanejats pendents
  observeEvent(input$aplicar_ocr, {
    noms <- ocr_pendent()
    req(length(noms) > 0)
    removeModal()
    ocr_pendent(character())

    withProgress(message = tx("p_aplicant_ocr"), value = 0, {
      for (nom in noms) {
        incProgress(1 / (length(noms) + 1), detail = tx("p_ocr_executant", nom = nom))
        tryCatch({
          doc <- documents()[[nom]]
          req(doc)
          pdf_output <- file.path(dir_docs, paste0("ocr_", nom))

          # --force-ocr: rasteritza i reconeix totes les pàgines
          sortida <- system2("ocrmypdf",
            args = c("-l", "cat+spa+eng", "--force-ocr",
                     shQuote(doc$path), shQuote(pdf_output)),
            stdout = TRUE, stderr = TRUE
          )
          if (!file.exists(pdf_output)) {
            stop(paste(c(tx("p_ocr_sense_sort"), tail(sortida, 3)), collapse = "\n"))
          }

          actualitzar_doc(nom, path = pdf_output, anotat = NULL,
                          versio = (doc$versio %||% 0) + 1)
          reg("ocr")

          diag_nou <- diagnosticar(pdf_output)
          if (isTRUE(diag_nou$has_text)) {
            showNotification(HTML(tx("p_ocr_ok", nom = esc(nom), pagines = diag_nou$pages %||% "?")),
                             type = "message", duration = 10)
          } else {
            showNotification(HTML(tx("p_ocr_sense_text", nom = esc(nom))), type = "warning", duration = 10)
          }
        }, error = function(e) {
          showNotification(
            HTML(tx("p_ocr_err", nom = esc(nom), missatge = gsub("\n", "<br>", esc(conditionMessage(e))))),
            type = "error", duration = 15
          )
        })
      }
    })
  })

  # ============================================================
  # NAVEGACIÓ ENTRE PDFs
  # ============================================================
  output$selector_documents <- renderUI({
    noms <- names(documents())
    actiu <- doc_actiu()
    if (length(noms) < 2 || is.null(actiu)) return(NULL)
    pos <- match(actiu, noms)

    tags$div(
      style = "display: flex; align-items: center; gap: 8px; margin-bottom: 10px; padding: 0 7px;",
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

  canviar_document <- function(nom) {
    if (!is.null(nom) && nom %in% names(documents()) && !identical(nom, doc_actiu())) {
      doc_actiu(nom)
    }
  }
  observeEvent(input$document_actiu, canviar_document(input$document_actiu))

  # --- Cerca en tots els PDFs (R/cerca.R) ---
  # El text de cada PDF s'extreu la primera vegada i es guarda per ruta i data
  # de modificació (l'OCR o "continuar des de l'anotat" canvien el fitxer)
  cache_text <- new.env()
  text_pdf <- function(ruta) {
    clau <- paste(ruta, file.mtime(ruta))
    if (is.null(cache_text[[clau]])) cache_text[[clau]] <- text_cerca_pdf(ruta)
    cache_text[[clau]]
  }
  servidor_cerca(
    input, output, session,
    textos = reactive(lapply(documents(), function(d) list(tipus = "pdf", text = text_pdf(d$path)))),
    doc_actiu = doc_actiu,
    obrir_doc = canviar_document,
    tx = tx,
    registrar = reg
  )
  observeEvent(input$doc_anterior, {
    noms <- names(documents())
    pos <- match(doc_actiu(), noms)
    if (!is.na(pos) && pos > 1) canviar_document(noms[pos - 1])
  })
  observeEvent(input$doc_seguent, {
    noms <- names(documents())
    pos <- match(doc_actiu(), noms)
    if (!is.na(pos) && pos < length(noms)) canviar_document(noms[pos + 1])
  })

  # ============================================================
  # ANOTACIONS
  # ============================================================

  # Afegir una anotació pendent al PDF actiu. Retorna TRUE si s'ha afegit
  afegir_nota <- function(text, comentari) {
    nom <- doc_actiu()
    if (is.null(nom)) {
      showNotification(tx("p_puja_primer"), type = "warning")
      return(FALSE)
    }
    nova <- list(
      text = trimws(text),
      comentari = trimws(comentari),
      usuari = nom_o_anonim(input$nom_usuari)
    )
    actualitzar_doc(nom, notes = c(notes_actuals(), list(nova)))
    reg("anotacio")
    TRUE
  }

  observeEvent(input$afegir, {
    if (is.null(input$text_buscar) || trimws(input$text_buscar) == "") {
      showNotification(tx("p_escriu_text"), type = "warning")
      return()
    }
    if (is.null(input$comentari) || trimws(input$comentari) == "") {
      showNotification(tx("p_escriu_coment"), type = "warning")
      return()
    }
    if (!afegir_nota(input$text_buscar, input$comentari)) return()

    showNotification(tx("p_nota_afegida"), type = "message", duration = 2)
    updateTextAreaInput(session, "text_buscar", value = "")
    updateTextAreaInput(session, "comentari", value = "")
  })

  # Llista d'anotacions pendents
  output$llista_anotacions <- renderUI({
    notes <- notes_actuals()

    if (length(notes) == 0) {
      return(tags$div(
        style = "text-align: center; padding: 40px; color: #999;",
        tags$h5(tx("p_llista_buida_t")),
        tags$p(tx("p_llista_buida_p"))
      ))
    }

    lapply(seq_along(notes), function(i) {
      nota <- notes[[i]]
      tags$div(
        style = "background: white; border-left: 4px solid #28a745; padding: 15px; margin-bottom: 15px; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.08);",

        tags$div(
          style = "display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px;",
          tags$strong(paste0("#", i, " - 👤 ", nota$usuari), style = "color: #28a745;"),
          # Un sol input per a tots els botons (evita observadors duplicats)
          tags$button(
            class = "btn btn-sm btn-danger", "🗑️",
            onclick = sprintf("Shiny.setInputValue('eliminar_nota', %d, {priority: 'event'})", i)
          )
        ),

        tags$div(
          style = "background: #e8f5e9; padding: 8px; border-radius: 4px; margin-bottom: 8px;",
          tags$strong(tx("p_buscar"), " "),
          HTML(enriquir_text(nota$text))
        ),

        tags$div(
          style = "color: #333;",
          tags$strong(tx("p_comentari"), " "),
          HTML(gsub("\n", "<br>", enriquir_text(nota$comentari)))
        )
      )
    })
  })

  # Esborrar anotació pendent
  observeEvent(input$eliminar_nota, {
    i <- input$eliminar_nota
    notes <- notes_actuals()
    req(doc_actiu(), i >= 1, i <= length(notes))
    actualitzar_doc(doc_actiu(), notes = notes[-i])
    showNotification(tx("p_nota_esborrada"), type = "warning", duration = 1)
  })

  # Anotacions ja incloses al PDF (el generat o, si no n'hi ha, el d'entrada)
  output$box_anotacions_pdf <- renderUI({
    doc <- doc_actual()
    notes_pdf <- (if (!is.null(anotat_actual())) doc$notes_pdf else doc$notes_base) %||% list()
    if (length(notes_pdf) == 0) return(NULL)

    box(
      width = 12,
      title = tx("p_box_pdf", n = length(notes_pdf)),
      status = "primary",
      solidHeader = TRUE,
      collapsible = TRUE,
      collapsed = FALSE,

      tags$div(
        style = "max-height: 600px; overflow-y: auto;",

        lapply(seq_along(notes_pdf), function(i) {
          nota <- notes_pdf[[i]]
          tags$div(
            style = "background: linear-gradient(135deg, #e3f2fd 0%, #bbdefb 100%); border-left: 5px solid #2196F3; padding: 18px; margin-bottom: 15px; border-radius: 10px; box-shadow: 0 3px 8px rgba(0,0,0,0.1);",

            tags$div(
              style = "display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px; padding-bottom: 8px; border-bottom: 2px solid rgba(33, 150, 243, 0.3);",
              tags$strong(paste0("#", i, " - 👤 ", nota$usuari), style = "color: #1976D2; font-size: 15px;"),
              tags$span(
                style = "background: #2196F3; color: white; padding: 4px 10px; border-radius: 12px; font-size: 11px; font-weight: 600;",
                tx("p_al_pdf")
              )
            ),

            tags$div(
              style = "background: white; padding: 12px; border-radius: 6px; margin-bottom: 12px; border: 1px solid #e3f2fd;",
              tags$div(style = "color: #555; font-weight: 600; margin-bottom: 6px; font-size: 12px;", tx("p_text_ident")),
              tags$div(style = "color: #333; font-size: 13px; font-style: italic;", HTML(enriquir_text(nota$text)))
            ),

            tags$div(
              style = "background: white; padding: 14px; border-radius: 6px; border: 1px solid #e3f2fd;",
              tags$div(style = "color: #555; font-weight: 600; margin-bottom: 8px; font-size: 12px;", tx("p_comentari")),
              tags$div(
                style = "color: #333; line-height: 1.6; font-size: 13px; max-height: 300px; overflow-y: auto;",
                HTML(gsub("\n", "<br>", enriquir_text(nota$comentari)))
              )
            )
          )
        })
      )
    )
  })

  # Netejar llista d'anotacions pendents
  observeEvent(input$netejar_llista, {
    if (length(notes_actuals()) > 0) {
      actualitzar_doc(doc_actiu(), notes = list())
      showNotification(tx("p_llista_netejada"), type = "warning", duration = 2)
    } else {
      showNotification(tx("p_llista_ja_buida"), type = "message", duration = 2)
    }
  })

  # ============================================================
  # GENERAR PDF ANOTAT (PyMuPDF) - del PDF actiu
  # ============================================================
  observeEvent(input$generar_pdf, {
    nom <- doc_actiu()
    doc <- doc_actual()
    notes <- notes_actuals()

    if (is.null(doc) || !file.exists(doc$path)) {
      showNotification(tx("p_pdf_no_trobat"), type = "error")
      return()
    }
    if (length(notes) == 0) {
      showNotification(tx("p_minim_una"), type = "warning")
      return()
    }

    withProgress(message = tx("p_generant"), value = 0, {
      tryCatch({
        # JSON temporal amb les anotacions
        json_temp <- tempfile(fileext = ".json")
        writeLines(toJSON(notes, auto_unbox = TRUE, pretty = TRUE), json_temp, useBytes = TRUE)

        incProgress(0.5)

        output_path <- file.path(dir_anotats, nom)

        # Script Python temporal (rutes passades com a literals JSON segurs)
        script_py <- tempfile(fileext = ".py")
        writeLines(sprintf("
import sys
import os
sys.path.insert(0, %s)
os.chdir(%s)
from anotar_pdf import processar_anotacions_json
processar_anotacions_json(%s, %s, %s)
sys.stdout.flush()
", js_str(session_pdf_dir), js_str(session_pdf_dir), js_str(doc$path), js_str(json_temp), js_str(output_path)),
          script_py)

        # Mateix Python que s'ha configurat (té PyMuPDF)
        output_msg <- system2(python_path %||% "python3", args = shQuote(script_py),
                              stdout = TRUE, stderr = TRUE)
        unlink(c(script_py, json_temp))

        cat("\n🐍 SORTIDA PYTHON:\n", paste(output_msg, collapse = "\n"), "\n\n")
        incProgress(1)

        if (!file.exists(output_path)) stop(tx("p_err_generat"))

        # El PDF generat conté les anotacions del PDF d'entrada més les pendents
        actualitzar_doc(nom, anotat = output_path, versio = (doc$versio %||% 0) + 1,
                        notes_pdf = c(doc$notes_base, notes))
        reg("generar_pdf", length(notes))

        # Interpretar la sortida de Python (missatges d'anotar_pdf.py)
        num_afegides <- sum(grepl("anotacions afegides", output_msg))
        num_no_trobades <- sum(grepl("No s'ha trobat el text", output_msg))

        if (length(output_msg) == 0) {
          showNotification(tx("p_sense_logs"), type = "warning", duration = 5)
        } else if (any(grepl("No s'ha afegit cap anotació", output_msg))) {
          debug_lines <- grep("DEBUG:|Primeres paraules del PDF:", output_msg, value = TRUE)
          showNotification(
            HTML(paste0(
              tx("p_cap_trobada"),
              if (length(debug_lines) > 0) paste0("<br><br><small>", paste(esc(debug_lines), collapse = "<br>"), "</small>") else ""
            )),
            type = "error", duration = 15
          )
        } else if (num_no_trobades > 0) {
          showNotification(HTML(tx("p_algunes", ok = num_afegides, ko = num_no_trobades)),
                           type = "warning", duration = 10)
        } else {
          showNotification(HTML(tx("p_generat_ok", n = num_afegides)), type = "message", duration = 5)
        }

      }, error = function(e) {
        error_msg <- e$message
        if (grepl("protegit|encrypted", error_msg, ignore.case = TRUE)) {
          error_msg <- tx("p_err_protegit")
        } else if (grepl("text extractible", error_msg, ignore.case = TRUE)) {
          error_msg <- tx("p_err_escanejat")
        }
        showNotification(
          HTML(paste0("<strong>", tx("p_err_processant"), "</strong><br>", esc(error_msg))),
          type = "error", duration = 10
        )
      })
    })
  })

  # Continuar anotant sobre el PDF anotat
  output$bloc_mes_anotacions <- renderUI({
    req(anotat_actual())
    tagList(
      hr(),
      tags$div(
        style = "background: #e7f3ff; padding: 12px; border-radius: 6px; border-left: 4px solid #2196F3; margin-bottom: 10px;",
        tags$div(style = "color: #0c5460; font-weight: 600; margin-bottom: 5px; font-size: 12px;", tx("p_mes_titol")),
        tags$div(style = "color: #0c5460; font-size: 11px; margin-bottom: 8px;", tx("p_mes_text")),
        actionButton("reiniciar_amb_anotat", tx("p_mes_boto"),
                    class = "btn-info btn-sm",
                    style = "width: 100%; font-size: 11px;")
      )
    )
  })

  observeEvent(input$reiniciar_amb_anotat, {
    nom <- doc_actiu()
    anotat <- anotat_actual()
    if (is.null(anotat)) {
      showNotification(tx("p_anotat_no_disp"), type = "error")
      return()
    }
    # El PDF anotat passa a ser l'entrada; les anotacions noves s'hi acumulen
    nou_path <- file.path(dir_docs, paste0("acumulat_", nom))
    file.copy(anotat, nou_path, overwrite = TRUE)
    actualitzar_doc(nom, path = nou_path, anotat = NULL, notes = list(),
                    notes_base = doc_actual()$notes_pdf,
                    versio = (doc_actual()$versio %||% 0) + 1)
    showNotification(HTML(tx("p_base_ok")), type = "message", duration = 5)
  })

  # ============================================================
  # DESCÀRREGUES
  # ============================================================

  # PDFs que ja tenen versió anotada
  noms_anotats <- function() {
    docs <- documents()
    Filter(function(nom) !is.null(docs[[nom]]$anotat) && file.exists(docs[[nom]]$anotat), names(docs))
  }

  output$botons_descarregar <- renderUI({
    anotats <- noms_anotats()
    if (length(anotats) == 0) return(NULL)
    tagList(
      tags$label(style = "color: white; font-weight: 500; font-size: 13px; margin-bottom: 10px; display: block;",
                 tx("p_desc_titol")),
      if (!is.null(anotat_actual())) tagList(
        downloadButton("descarregar_pdf", "📄 PDF", class = "btn-success",
                      style = "width: 100%; margin-bottom: 8px;"),
        downloadButton("descarregar_json", "📋 JSON", class = "btn-info",
                      style = "width: 100%; margin-bottom: 8px;")
      ),
      downloadButton("descarregar_zip",
                     if (length(anotats) > 1) tx("p_desc_zip_tots") else "📦 ZIP",
                     class = "btn-primary", style = "width: 100%;")
    )
  })

  # Anotacions del PDF anotat (el generat, si n'hi ha)
  totes_notes <- function(doc) {
    if (!is.null(doc$anotat) && file.exists(doc$anotat)) doc$notes_pdf else c(doc$notes_base, doc$notes)
  }

  output$descarregar_pdf <- downloadHandler(
    filename = function() {
      paste0(tools::file_path_sans_ext(doc_actiu()), "_anotat_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".pdf")
    },
    content = function(file) {
      reg("descarrega", "pdf")
      file.copy(anotat_actual(), file)
    }
  )

  output$descarregar_json <- downloadHandler(
    filename = function() {
      paste0(tools::file_path_sans_ext(doc_actiu()), "_anotacions_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".json")
    },
    content = function(file) {
      reg("descarrega", "json")
      writeLines(toJSON(totes_notes(doc_actual()), auto_unbox = TRUE, pretty = TRUE), file, useBytes = TRUE)
    }
  )

  # ZIP amb tots els PDFs anotats, els seus JSON i un README
  output$descarregar_zip <- downloadHandler(
    filename = function() {
      paste0("comenta_pdf_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".zip")
    },
    content = function(file) {
      reg("descarrega", "zip")
      temp_dir <- tempfile()
      dir.create(temp_dir)
      on.exit(unlink(temp_dir, recursive = TRUE), add = TRUE)

      docs <- documents()
      readme <- paste0("COMENTA PDF - ", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n")
      for (nom in noms_anotats()) {
        base <- tools::file_path_sans_ext(nom)
        notes <- totes_notes(docs[[nom]])
        file.copy(docs[[nom]]$anotat, file.path(temp_dir, paste0(base, "_anotat.pdf")))
        writeLines(toJSON(notes, auto_unbox = TRUE, pretty = TRUE),
                   file.path(temp_dir, paste0(base, "_anotacions.json")), useBytes = TRUE)
        readme <- paste0(
          readme, "\n=== ", nom, " (", length(notes), ") ===\n",
          paste(vapply(seq_along(notes), function(i) {
            n <- notes[[i]]
            paste0(i, ". ", n$text, "\n   👤 ", n$usuari, "\n   💬 ", n$comentari, "\n")
          }, character(1)), collapse = "\n")
        )
      }
      writeLines(readme, file.path(temp_dir, "README.txt"), useBytes = TRUE)

      zip(file, list.files(temp_dir, full.names = TRUE), flags = "-j -q")
    }
  )

  # ============================================================
  # VISOR PDF
  # ============================================================
  # Què mostra el visor: només canvia amb el document, el fitxer o la versió
  # (afegir notes no ha de recarregar el PDF)
  visor_actual <- reactiveVal(NULL)
  observe({
    doc <- doc_actual()
    if (is.null(doc)) {
      visor_actual(NULL)
      return()
    }
    anotat <- !is.null(doc$anotat) && file.exists(doc$anotat)
    visor_actual(list(
      nom = doc_actiu(),
      anotat = anotat,
      ruta = if (anotat) doc$anotat else doc$path,
      versio = doc$versio %||% 0
    ))
  })

  output$visor_pdf <- renderUI({
    visor <- visor_actual()

    if (is.null(visor)) {
      return(tags$div(
        style = "text-align: center; padding: 40px; color: #999;",
        tags$h5(tx("p_cap_pdf")),
        tags$p(tx("p_cap_pdf_text"))
      ))
    }

    anotat <- visor$anotat
    nom_actual <- visor$nom
    # URL relativa a la carpeta de la sessió; ?v= evita que el navegador
    # mostri una versió antiga quan es torna a generar el PDF
    relativa <- substring(visor$ruta, nchar(session_pdf_dir) + 2)
    url <- paste0(ruta_web, "/", paste(vapply(strsplit(relativa, "/")[[1]], URLencode, character(1), reserved = TRUE), collapse = "/"),
                  "?v=", visor$versio)

    tagList(
      if (anotat) {
        tags$div(
          style = "background: #d4edda; border: 1px solid #c3e6cb; padding: 10px; margin-bottom: 10px; border-radius: 4px; text-align: center;",
          tags$span(style = "color: #155724; font-weight: 600;", tx("p_mostrant_anotat"))
        )
      } else {
        tags$div(
          style = "background: #cce5ff; border: 1px solid #b8daff; padding: 10px; margin-bottom: 10px; border-radius: 4px; text-align: center;",
          tags$span(style = "color: #004085; font-weight: 600;", tx("p_mostrant_orig"))
        )
      },

      tags$div(style = "font-size: 12px; color: #555; margin-bottom: 6px; text-align: center;",
               tx("p_sel_ajuda")),

      # Visor PDF.js amb text seleccionable (www/pdf_selector.html);
      # el PDF és a ../ perquè el visor és dins de www/
      tags$iframe(
        id = "visor_pdf_frame",
        `data-doc` = nom_actual,
        src = paste0("www/pdf_selector.html",
                     "?file=", URLencode(paste0("../", url), reserved = TRUE),
                     "&doc=", URLencode(nom_actual, reserved = TRUE),
                     "&lang=", isolate(idioma())),
        width = "100%",
        height = "calc(100vh - 200px)",
        style = "border: 1px solid #dee2e6; display: block; min-height: 700px;"
      )
    )
  })

  # ============================================================
  # CERCA RÀPIDA (PubMed, NCBI Gene, UniProt)
  # ============================================================
  cercar_web <- function(web, url_base) {
    text <- trimws(input$text_buscar %||% "")
    if (text == "") {
      showNotification(tx("p_escriu_cerca"), type = "warning", duration = 3)
      return()
    }
    url <- paste0(url_base, URLencode(text, reserved = TRUE))
    runjs(sprintf("window.open(%s, '_blank');", js_str(url)))
    showNotification(tx("p_cercant", text = substr(text, 1, 50), web = web), type = "message", duration = 3)
  }
  observeEvent(input$cerca_pubmed, cercar_web("PubMed", "https://pubmed.ncbi.nlm.nih.gov/?term="))
  observeEvent(input$cerca_ncbi_gene, cercar_web("NCBI Gene", "https://www.ncbi.nlm.nih.gov/gene/?term="))
  observeEvent(input$cerca_uniprot, cercar_web("UniProt", "https://www.uniprot.org/uniprotkb?query="))

  # ============================================================
  # ESTAT
  # ============================================================
  output$status <- renderText({
    n <- length(notes_actuals())
    if (!is.null(anotat_actual())) {
      tx("p_st_processades", n = length(doc_actual()$notes_pdf))
    } else if (n > 0) {
      tx("p_st_preparades", n = n)
    } else {
      tx("p_st_afegeix")
    }
  })
}

# UI com a funció: la petició inicial porta les capçaleres reals (idioma del
# navegador, IP via Apache). script_registre() només n'envia dades derivades.
ui <- function(req) {
  tagList(ui_pagina(idioma_peticio(req)), script_registre(req))
}

shinyApp(ui = ui, server = server)
