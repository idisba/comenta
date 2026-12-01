library(Comenta)
# ============================================================
# Comenta gràfics - Exportació de gràfics a PowerPoint
# Converteix imatges PNG i objectes ggplot en gràfics vectorials editables
# Interfície en català, castellà o anglès (veure R/i18n.R)
# ============================================================

library(shiny)
library(bs4Dash)
library(shinyjs)
library(ggplot2)
library(magick)
library(imager)
library(officer)
library(rvg)
library(shinycssloaders)
library(parallel)

# Convertir una imatge PNG en un ggplot de polígons (un per zona de color)
#   ruta: fitxer PNG; num_colors: colors després de quantificar;
#   upscale: factor d'augment de resolució; tx: traducció;
#   progres(valor, detall): avança la barra de progrés
# Retorna list(grafic, amplada, alcada)
vectoritzar_png <- function(ruta, num_colors, upscale, tx, progres = function(...) NULL) {
  progres(0.1, tx("g_det_carregant"))
  img_magick <- image_read(ruta) |>
    image_convert(colorspace = "sRGB") |>
    image_background("white", flatten = TRUE)

  # Quantificar els colors abans d'augmentar la resolució (més estable)
  progres(0.2, tx("g_det_quantificant", colors = num_colors))
  img_magick <- image_quantize(img_magick, max = num_colors, dither = FALSE)

  if (upscale > 1) {
    progres(0.15, tx("g_det_upscale", x = upscale))
    info_orig <- image_info(img_magick)
    img_magick <- image_resize(
      img_magick,
      paste0(info_orig$width * upscale, "x", info_orig$height * upscale),
      filter = "Lanczos"
    )
  }
  info <- image_info(img_magick)

  # Matriu de colors hexadecimals
  progres(0.1, tx("g_det_colors"))
  temp_file <- tempfile(fileext = ".png")
  on.exit(unlink(temp_file), add = TRUE)
  image_write(img_magick, temp_file, format = "png", quality = 100)
  img <- load.image(temp_file)
  if (spectrum(img) == 1) img <- imager::add.color(img)  # escala de grisos -> RGB

  hex_mat <- matrix(
    rgb(as.matrix(channel(img, 1)), as.matrix(channel(img, 2)), as.matrix(channel(img, 3))),
    nrow = dim(img)[1], ncol = dim(img)[2]
  )
  colors_unics <- unique(as.vector(hex_mat))

  # Excloure els colors gairebé blancs (fons)
  colors_dibuix <- colors_unics[colMeans(col2rgb(colors_unics)) < 250]
  if (length(colors_dibuix) == 0) stop(tx("g_err_clara"))

  # Polígons de cada color (en paral·lel)
  progres(0.25, tx("g_det_poligons", n = length(colors_dibuix)))
  num_cores <- max(1, min(parallel::detectCores() - 1, length(colors_dibuix)))
  llista_poligons <- parallel::mclapply(colors_dibuix, function(col_hex) {
    mascara <- (hex_mat == col_hex) * 1
    contorns <- contourLines(x = 1:nrow(mascara), y = 1:ncol(mascara), z = mascara, levels = 0.5)
    if (length(contorns) == 0) return(NULL)
    do.call(rbind, lapply(seq_along(contorns), function(i) {
      data.frame(x = contorns[[i]]$x, y = -contorns[[i]]$y, id = paste0(col_hex, "_", i),
                 color = col_hex, stringsAsFactors = FALSE)
    }))
  }, mc.cores = num_cores)
  llista_poligons <- Filter(Negate(is.null), llista_poligons)
  if (length(llista_poligons) == 0) stop(tx("g_err_poligons"))

  progres(0.15, tx("g_det_vectorial"))
  grafic <- ggplot(do.call(rbind, llista_poligons), aes(x = x, y = y, group = id, fill = color)) +
    geom_polygon(color = NA, linewidth = 0) +
    scale_fill_identity() +
    coord_fixed() +
    theme_void() +
    theme(plot.margin = margin(0, 0, 0, 0))

  list(grafic = grafic, amplada = info$width, alcada = info$height)
}

# UI en l'idioma de la petició (?lang=xx o idioma del navegador)
ui_pagina <- function(idioma) {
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
          tx("g_subtitol")
        )
      )
    )
  ),
  sidebar = dashboardSidebar(
    tags$div(style = "padding: 15px 12px;",
      selector_idioma(idioma),
      # Estat de la IA: obre la finestra de configuració
      boto_config_ia(),

      # Informació general (plegada)
      seccio_lateral(
        NULL, tx("sec_info"), obert = FALSE, classe = "info",
        tags$div(class = "ajuda-lateral", tags$strong(tx("g_formats_titol")), tags$br(), tx("g_formats_text"))
      ),

      # 1. Gràfic: PNG o ggplot
      seccio_lateral(
        1, tx("sec_grafic"),
        radioButtons("tipus_carrega", tx("g_tipus_entrada"),
                     choices = setNames(c("png", "ggplot"), c(tx("g_opcio_png"), tx("g_opcio_gg"))),
                     selected = "png"),
        conditionalPanel(
          condition = "input.tipus_carrega == 'png'",
          fileInput("pujar_png", NULL, accept = c("image/png", ".png"),
                    buttonLabel = tx("g_boto_png"),
                    placeholder = tx("puja_cap")),
          sliderInput("num_colors", tx("g_num_colors"), min = 2, max = 32, value = 16, step = 1),
          selectInput("upscale_factor", tx("g_upscale"),
                      choices = setNames(1:4, c(tx("g_up1"), tx("g_up2"), tx("g_up3"), tx("g_up4"))),
                      selected = 1),
          tags$div(class = "ajuda-lateral", style = "margin-top: -10px;", tx("g_upscale_avis")),
          # Avís d'alta resolució
          conditionalPanel(
            condition = "input.upscale_factor == '3' || input.upscale_factor == '4'",
            tags$div(
              style = "background: rgba(255, 152, 0, 0.15); padding: 8px; border-radius: 6px; border-left: 4px solid #ff9800; margin-bottom: 10px;",
              tags$div(style = "color: white; font-size: 10px; font-weight: 600; margin-bottom: 3px;", tx("g_alta_titol")),
              tags$div(style = "color: rgba(255,255,255,0.9); font-size: 9px; line-height: 1.3;", tx("g_alta_text"))
            )
          )
        ),
        conditionalPanel(
          condition = "input.tipus_carrega == 'ggplot'",
          fileInput("pujar_ggplot", NULL, accept = c(".rds", ".RDS"),
                    buttonLabel = tx("g_boto_gg"),
                    placeholder = tx("puja_cap"))
        )
      ),

      # 2. Assistent IA (peu de figura i traducció d'etiquetes, només ggplot)
      seccio_lateral(
        2, tx("ia_titol"),
        conditionalPanel(
          condition = "input.tipus_carrega == 'ggplot'",
          tags$div(class = "ajuda-lateral", tx("g_ia_ajuda")),
          # Idioma del peu i de la traducció (per defecte, el de la interfície)
          selectInput("ia_idioma", tx("g_ia_idioma"),
                      choices = NOMS_IDIOMA_IA, selected = IDIOMA_IA[[idioma]], selectize = FALSE),
          actionButton("ia_peu", tx("g_ia_peu"), class = "btn-light btn-sm",
                       style = "width: 100%; font-weight: 600; font-size: 11px; margin-bottom: 6px;"),
          actionButton("ia_traduir_etiquetes", tx("g_ia_traduir"), class = "btn-light btn-sm",
                       title = tx("g_ia_traduir_ajuda"),
                       style = "width: 100%; font-weight: 600; font-size: 11px;"),
          uiOutput("boto_desfer")
        ),
        conditionalPanel(
          condition = "input.tipus_carrega == 'png'",
          tags$div(class = "ajuda-lateral", tx("g_ia_nomes_gg"))
        )
      ),

      # 3. PowerPoint
      seccio_lateral(
        3, tx("sec_powerpoint"),
        selectInput("mida_diapo", tx("g_mida"),
                    choices = setNames(c("full", "medium", "small"), c(tx("g_mida_completa"), "2/3", "1/2")),
                    selected = "full"),
        downloadButton("descarregar_pptx", tx("g_descarregar"),
                       icon = icon("file-powerpoint"),
                       class = "btn-success",
                       style = "width: 100%; margin: 0 0 8px;"),
        textOutput("status")
      )
    ),
    width = "350px"
  ),
  body = dashboardBody(
    tags$head(
      # Idioma de la sessió (input$idioma_ui)
      script_idioma(idioma),
      estil_lateral(),
      # Mida de la caixa de previsualització (per dibuixar-hi el gràfic) i
      # zoom amb Ctrl + roda del ratolí
      tags$script(HTML("
        $(document).on('shiny:connected', function() {
          var el = document.getElementById('contenidor_previ');
          if (!el) return;
          var enviar = function() {
            Shiny.setInputValue('mida_previ', { w: el.clientWidth - 20, h: el.clientHeight - 20 });
          };
          new ResizeObserver(enviar).observe(el);
          enviar();
          el.addEventListener('wheel', function(e) {
            if (!e.ctrlKey) return;
            e.preventDefault();
            Shiny.setInputValue('zoom_roda', e.deltaY < 0 ? 1 : -1, { priority: 'event' });
          }, { passive: false });
        });
      ")),
      tags$style(HTML("
        @import url('https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&display=swap');

        body, .sidebar, .main-header {
          font-family: 'Poppins', -apple-system, BlinkMacSystemFont, sans-serif !important;
        }

        .main-sidebar {
          background: linear-gradient(180deg, #9c27b0 0%, #7b1fa2 100%) !important;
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
          color: #4CAF50 !important;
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

        #status {
          color: #ffffff;
          background: rgba(255, 255, 255, 0.15);
          padding: 10px;
          border-radius: 8px;
          font-size: 11px;
          text-align: center;
        }

        .main-header {
          background: linear-gradient(135deg, #9c27b0 0%, #7b1fa2 100%) !important;
          box-shadow: 0 2px 10px rgba(156, 39, 176, 0.2);
        }

        .content-wrapper {
          background-color: #f5f6fa;
        }

        .plot-container {
          background: white;
          padding: 15px;
          border-radius: 8px;
          box-shadow: 0 2px 12px rgba(0, 0, 0, 0.06);
        }

        #preview_plot {
          width: 100%;
        }

        .shiny-plot-output {
          width: 100%;
        }

        /* La imatge es dibuixa a la mida exacta (zoom): no s'estira */
        .shiny-plot-output img {
          max-width: none;
          display: block;
        }

        /* Caixa de la previsualització: es pot desplaçar quan s'amplia */
        #contenidor_previ {
          height: 65vh;
          overflow: auto;
          position: relative;
        }

        .barra-zoom {
          display: flex;
          align-items: center;
          gap: 6px;
          margin-bottom: 8px;
        }

        .barra-zoom .btn {
          padding: 2px 10px;
        }

        /* Estil per l'spinner de càrrega */
        .load-container {
          position: absolute;
          top: 50%;
          left: 50%;
          transform: translate(-50%, -50%);
          z-index: 1000;
        }

        /* Animació de pulsació per l'status quan està carregant */
        @keyframes pulse {
          0%, 100% { opacity: 1; }
          50% { opacity: 0.5; }
        }

        .loading-status {
          animation: pulse 1.5s ease-in-out infinite;
        }
      "))
    ),
    useShinyjs(),

    # Finestra de configuració de la IA (s'obre des de la barra lateral)
    ui_config_ia(tx, idioma, amb_idioma = FALSE, amb_max_paraules = FALSE),
    box(
      width = 12,
      status = NULL,
      solidHeader = FALSE,
      collapsible = FALSE,
      title = tx("g_previsualitzacio"),
      div(
        class = "plot-container",
        # Zoom de la previsualització
        tags$div(
          class = "barra-zoom",
          actionButton("zoom_menys", "\u2212", class = "btn-sm btn-outline-secondary", title = tx("pdf_zoom_menys")),
          tags$span(style = "min-width: 50px; text-align: center; font-size: 13px;", textOutput("zoom_valor", inline = TRUE)),
          actionButton("zoom_mes", "+", class = "btn-sm btn-outline-secondary", title = tx("pdf_zoom_mes")),
          actionButton("zoom_ajustar", "\u2194", class = "btn-sm btn-outline-secondary", title = tx("g_zoom_ajustar"))
        ),
        tags$div(
          id = "contenidor_previ",
          withSpinner(
            plotOutput("preview_plot", width = "100%", height = "100%"),
            type = 6,
            color = "#9c27b0",
            size = 1.5
          )
        )
      )
    ),
    # Peu de figura i text alternatiu (manuals o generats amb la IA)
    box(
      width = 12,
      status = NULL,
      solidHeader = FALSE,
      collapsible = TRUE,
      title = tx("g_peu_titol"),
      uiOutput("avis_peu_ia"),
      textAreaInput("peu_figura", tx("g_peu"), placeholder = tx("g_peu_ph"), rows = 3, width = "100%"),
      textAreaInput("text_alt", tx("g_alt"), placeholder = tx("g_alt_ph"), rows = 2, width = "100%"),
      checkboxInput("peu_al_ppt", tx("g_peu_ppt"), value = TRUE),
      tags$div(style = "height: 40px;")
    ),
    tags$div(
      style = "position: fixed; bottom: 0; left: 0; right: 0; background: rgba(255,255,255,0.95); padding: 10px; text-align: center; font-size: 11px; color: #666; border-top: 1px solid #dee2e6; z-index: 1000; backdrop-filter: blur(5px);",
      HTML('Comenta v1.0.0 | <a href="https://github.com/idisba/comenta" target="_blank" style="color: #007bff;">GitHub</a> | MIT License | IDISBA Bioinformàtica')
    )
  )
  )
}

ui <- function(req) {
  ui_pagina(idioma_peticio(req))
}

server <- function(input, output, session) {

  # Idioma de la interfície (l'envia script_idioma() en connectar-se)
  idioma <- reactive(idioma_valid(input$idioma_ui))
  tx <- function(clau, ...) tr(clau, idioma(), ...)

  # Configurar resource path per www només si existeix
  if (dir.exists("www")) {
    addResourcePath("www", normalizePath("www"))
  }

  # Variables reactives
  grafic_actual <- reactiveVal(NULL)
  nom_fitxer <- reactiveVal(NULL)
  tipus_grafic <- reactiveVal(NULL)          # "png" o "ggplot"
  ultima_imatge_path <- reactiveVal(NULL)   # per reprocessar amb altres opcions
  status_text <- reactiveVal("")

  # Processar el PNG actual amb les opcions de la barra lateral
  processar_png <- function(titol_progres) {
    num_colors <- input$num_colors
    upscale <- as.numeric(input$upscale_factor)
    missatge <- tx("g_st_processant", colors = num_colors)
    if (upscale > 2) missatge <- paste0(missatge, tx("g_st_lent", x = upscale))
    status_text(missatge)

    withProgress(message = titol_progres, value = 0, {
      tryCatch({
        temps_inici <- Sys.time()
        res <- vectoritzar_png(ultima_imatge_path(), num_colors, upscale, tx,
                               progres = function(valor, detall) incProgress(valor, detail = detall))
        grafic_actual(res$grafic)
        tipus_grafic("png")
        incProgress(0.05, detail = tx("g_det_final"))

        segons <- round(as.numeric(difftime(Sys.time(), temps_inici, units = "secs")), 1)
        status_text(paste0(
          tx("g_st_ok_png", nom = nom_fitxer(), w = res$amplada, h = res$alcada, colors = num_colors),
          tx("g_st_temps", s = segons)
        ))
      }, error = function(e) {
        status_text(tx("g_st_error", e = conditionMessage(e)))
      })
    })
  }

  # Pujar una imatge PNG
  observeEvent(input$pujar_png, {
    req(input$pujar_png)
    ultima_imatge_path(input$pujar_png$datapath)
    nom_fitxer(input$pujar_png$name)
    processar_png(tx("g_prog_imatge"))
  })

  # Canviar el nombre de colors o la resolució: reprocessar la mateixa imatge
  observeEvent(list(input$num_colors, input$upscale_factor), {
    req(ultima_imatge_path(), identical(tipus_grafic(), "png"))
    processar_png(tx("g_prog_reprocessant"))
  }, ignoreInit = TRUE)

  # Pujar un ggplot desat en RDS
  observeEvent(input$pujar_ggplot, {
    req(input$pujar_ggplot)

    withProgress(message = tx("g_prog_gg"), value = 0, {
      tryCatch({
        incProgress(0.4, detail = tx("g_det_rds"))
        p <- readRDS(input$pujar_ggplot$datapath)
        if (!inherits(p, "gg") && !inherits(p, "ggplot")) {
          stop(tx("g_err_no_gg"))
        }

        grafic_actual(p)
        tipus_grafic("ggplot")
        nom_fitxer(input$pujar_ggplot$name)
        ultima_imatge_path(NULL)

        incProgress(0.6, detail = tx("g_det_final"))
        status_text(tx("g_st_ok_gg", nom = input$pujar_ggplot$name))
      }, error = function(e) {
        status_text(tx("g_st_error", e = conditionMessage(e)))
      })
    })
  })

  # Zoom: 1 = mida de la caixa. Ampliar torna a dibuixar el gràfic més gran
  # (no es pixela) i la caixa es pot desplaçar
  zoom <- reactiveVal(1)
  canviar_zoom <- function(factor) zoom(min(5, max(0.25, zoom() * factor)))
  observeEvent(input$zoom_mes, canviar_zoom(1.25))
  observeEvent(input$zoom_menys, canviar_zoom(1 / 1.25))
  observeEvent(input$zoom_ajustar, zoom(1))
  observeEvent(input$zoom_roda, canviar_zoom(if (input$zoom_roda > 0) 1.1 else 1 / 1.1))
  output$zoom_valor <- renderText(paste0(round(zoom() * 100), "%"))

  # Mida de la caixa (l'envia el navegador); s'espera que deixi de canviar
  mida_previ <- debounce(reactive(input$mida_previ), 300)
  mida_dibuix <- function(costat, defecte) {
    m <- mida_previ()
    base <- if (is.null(m[[costat]]) || m[[costat]] < 100) defecte else m[[costat]]
    round(base * zoom())
  }

  # Previsualització a la mida de la caixa multiplicada pel zoom
  output$preview_plot <- renderPlot({
    req(grafic_actual())
    tryCatch({
      print(grafic_actual())
    }, error = function(e) {
      plot.new()
      text(0.5, 0.5, tx("g_err_previ", e = conditionMessage(e)), cex = 1.2)
    })
  },
  width = function() mida_dibuix("w", 800),
  height = function() mida_dibuix("h", 600),
  res = 96)

  # Descarregar PowerPoint amb el gràfic vectorial editable
  output$descarregar_pptx <- downloadHandler(
    filename = function() {
      if (!is.null(nom_fitxer())) {
        paste0(tools::file_path_sans_ext(nom_fitxer()), "_editable.pptx")
      } else {
        "grafic_editable.pptx"
      }
    },
    content = function(file) {
      req(grafic_actual())

      withProgress(message = tx("g_prog_ppt"), value = 0, {
        tryCatch({
          incProgress(0.3, detail = tx("g_det_dml"))
          p_dml <- rvg::dml(ggobj = grafic_actual())

          # Ubicació (polzades, diapositiva de 10 x 7.5) segons la mida triada
          caixa <- switch(input$mida_diapo,
            "full"   = c(left = 0, top = 0, width = 10, height = 7.5),
            "medium" = c(left = 1, top = 1, width = 8, height = 6),
            "small"  = c(left = 2, top = 1.5, width = 6, height = 4.5)
          )
          peu <- trimws(input$peu_figura %||% "")
          alt <- trimws(input$text_alt %||% "")
          amb_peu <- isTRUE(input$peu_al_ppt) && nzchar(peu)
          # Amb peu, el gràfic s'escurça perquè el text hi càpiga a sota
          if (amb_peu) {
            caixa[["top"]] <- min(caixa[["top"]], 0.4)
            caixa[["height"]] <- min(caixa[["height"]], 6.0 - caixa[["top"]])
          }

          incProgress(0.4, detail = tx("g_det_presentacio"))
          doc <- read_pptx() |>
            add_slide(layout = "Title and Content", master = "Office Theme") |>
            ph_with(value = p_dml, location = ph_location(
              left = caixa[["left"]], top = caixa[["top"]],
              width = caixa[["width"]], height = caixa[["height"]]
            ))
          if (amb_peu) {
            doc <- ph_with(doc,
              value = fpar(ftext(peu, fp_text(font.size = 12))),
              location = ph_location(left = 0.5, top = caixa[["top"]] + caixa[["height"]] + 0.1,
                                     width = 9, height = 1.2)
            )
            # Notes de la diapositiva: un paràgraf per al peu i un per al text alternatiu
            paragrafs <- list(fpar(ftext(paste(tx("g_ppt_peu"), peu))))
            if (nzchar(alt)) paragrafs <- c(paragrafs, list(fpar(ftext(paste(tx("g_ppt_alt"), alt)))))
            doc <- set_notes(doc, value = do.call(block_list, paragrafs),
                             location = notes_location_type("body"))
          }
          print(doc, target = file)

          incProgress(0.3, detail = tx("g_det_final"))
          status_text(tx("g_st_ppt_ok"))
        }, error = function(e) {
          status_text(tx("g_st_ppt_err", e = conditionMessage(e)))
          message("Error PPTX: ", conditionMessage(e))
          # Rellançar perquè Shiny no serveixi un fitxer inexistent
          stop(e)
        })
      })
    }
  )

  output$status <- renderText({
    status_text()
  })

  # ============================================================
  # IA: peu de figura, text alternatiu i traducció d'etiquetes
  # ============================================================
  ia_ollama_disponible <- ollama_disponible()
  grafic_original <- reactiveVal(NULL)   # abans de traduir (per desfer)
  model_peu <- reactiveVal(NULL)         # model que ha generat el peu

  # Model, clau i estat de la IA (R/ui_lateral.R)
  config_ia <- servidor_config_ia(input, output, tx, ollama = ia_ollama_disponible)

  # Crida a la IA que ha de retornar un objecte JSON
  cridar_ia_json <- function(prompt) {
    cfg <- config_ia()
    model <- if (identical(cfg$model, "auto")) NULL else cfg$model
    resposta <- cridar_ia(prompt, cfg$proveidor, model, max_tokens = 1200, temperatura = 0.3,
                          clau = cfg$clau, url_base = cfg$url_base)
    dades <- llegir_json_ia(resposta)
    if (is.null(dades)) stop(tx("g_err_json"))
    list(dades = dades, model = attr(resposta, "model") %||% cfg$model)
  }

  error_ia <- function(e) {
    showNotification(paste(tx("err_ia"), conditionMessage(e)), type = "error", duration = 10)
  }

  # Peu de figura i text alternatiu
  observeEvent(input$ia_peu, {
    if (!identical(tipus_grafic(), "ggplot")) {
      showNotification(tx("g_err_cal_gg"), type = "warning")
      return()
    }
    withProgress(message = tx("g_prog_peu"), value = 0.3, {
      tryCatch({
        prompt <- prompt_peu_figura(descriure_ggplot(grafic_actual()), input$ia_idioma %||% "catala")
        res <- cridar_ia_json(prompt)
        updateTextAreaInput(session, "peu_figura", value = as.character(res$dades$caption %||% ""))
        updateTextAreaInput(session, "text_alt", value = as.character(res$dades$alt_text %||% ""))
        model_peu(res$model)
        showNotification(tx("fet_amb", model = res$model), type = "message", duration = 4)
      }, error = error_ia)
    })
  })

  output$avis_peu_ia <- renderUI({
    req(model_peu())
    tags$div(style = "color: #b45309; font-size: 12px; margin-bottom: 6px;",
             tx("g_peu_revisa", model = model_peu()))
  })

  # Traduir les etiquetes del ggplot (títol, eixos, llegendes)
  observeEvent(input$ia_traduir_etiquetes, {
    if (!identical(tipus_grafic(), "ggplot")) {
      showNotification(tx("g_err_cal_gg"), type = "warning")
      return()
    }
    etiquetes <- etiquetes_ggplot(grafic_actual())
    if (length(etiquetes) == 0) {
      showNotification(tx("g_err_sense_etiquetes"), type = "warning")
      return()
    }
    withProgress(message = tx("g_prog_traduir"), value = 0.3, {
      tryCatch({
        res <- cridar_ia_json(prompt_traduir_etiquetes(etiquetes, input$ia_idioma %||% "angles"))
        # Es guarda l'original només la primera vegada (es pot traduir diverses vegades)
        if (is.null(grafic_original())) grafic_original(grafic_actual())
        grafic_actual(aplicar_etiquetes(grafic_actual(), res$dades))
        n <- length(intersect(names(res$dades), names(etiquetes)))
        desti <- names(NOMS_IDIOMA_IA)[NOMS_IDIOMA_IA == (input$ia_idioma %||% "angles")]
        status_text(tx("g_st_traduit", n = n, llengua = desti))
        showNotification(tx("fet_amb", model = res$model), type = "message", duration = 4)
      }, error = error_ia)
    })
  })

  output$boto_desfer <- renderUI({
    req(grafic_original())
    actionLink("desfer_traduccio", tx("g_ia_desfer"),
               style = "color: white; font-size: 11px; display: block; margin-top: 6px;")
  })
  observeEvent(input$desfer_traduccio, {
    req(grafic_original())
    grafic_actual(grafic_original())
    grafic_original(NULL)
    status_text(tx("g_st_desfet"))
  })

  # Un gràfic nou anul·la el zoom, la traducció i el peu anteriors
  observeEvent(list(input$pujar_png, input$pujar_ggplot), {
    zoom(1)  # el gràfic nou es mostra sencer
    grafic_original(NULL)
    model_peu(NULL)
    updateTextAreaInput(session, "peu_figura", value = "")
    updateTextAreaInput(session, "text_alt", value = "")
  }, ignoreInit = TRUE)
}

shinyApp(ui = ui, server = server)
