#' Traduccions de la interfície (i18n)
#'
#' Textos de les apps en català (ca), castellà (es) i anglès (en), als
#' fitxers inst/i18n/<idioma>.json. L'idioma es tria amb el paràmetre d'URL `?lang=xx`; si no hi
#' és, s'agafa el del navegador (Accept-Language) i, si no és cap dels
#' disponibles, el català.
#'
#' Els textos poden portar variables entre claus, p. ex. "\{model\}", que se
#' substitueixen a tr() (R) i a tr() de auto_interpret.js.

# Idiomes disponibles (codi = nom que es mostra)
IDIOMES_UI <- c(ca = "CA", es = "ES", en = "EN")

# Idioma de la interfície -> idioma de resposta de la IA
IDIOMA_IA <- c(ca = "catala", es = "espanyol", en = "angles")

# Els textos són a inst/i18n/<idioma>.json (un fitxer per idioma) i les
# plantilles de la IA a inst/i18n/plantilles_ia.json. Es llegeixen la primera
# vegada que calen i es guarden a memòria.
.cache_i18n <- new.env(parent = emptyenv())

#' Llegir un fitxer JSON de traduccions (inst/i18n/<nom>.json)
#'
#' @param nom Nom del fitxer sense extensió (p. ex. "ca" o "plantilles_ia")
#' @return Llista amb el contingut del fitxer
llegir_i18n <- function(nom) {
  if (is.null(.cache_i18n[[nom]])) {
    ruta <- system.file("i18n", paste0(nom, ".json"), package = "Comenta")
    if (!nzchar(ruta)) stop("Falta el fitxer de traduccions inst/i18n/", nom, ".json")
    .cache_i18n[[nom]] <- jsonlite::read_json(ruta)
  }
  .cache_i18n[[nom]]
}

#' Diccionari de la interfície en tots els idiomes
#'
#' @return Llista amb un element per idioma (ca, es, en); cadascun és una
#'   llista clau = text
traduccions <- function() {
  stats::setNames(lapply(names(IDIOMES_UI), llegir_i18n), names(IDIOMES_UI))
}

#' Traduir un text de la interfície
#'
#' @param clau Clau del diccionari (inst/i18n/<idioma>.json)
#' @param idioma Codi d'idioma (ca, es, en)
#' @param ... Valors per substituir les variables \{nom\} del text. No els
#'   anomeneu amb un prefix de "clau" o "idioma" (p. ex. i, id, c): R els
#'   confondria amb aquests arguments (coincidència parcial de noms).
#' @return Text traduït (si falta, el català; si tampoc hi és, la clau)
#' @examples
#' tr("fet_amb", "en", model = "gemini-2.5-flash")
tr <- function(clau, idioma = "ca", ...) {
  text <- llegir_i18n(idioma_valid(idioma))[[clau]] %||% llegir_i18n("ca")[[clau]] %||% clau
  valors <- list(...)
  for (nom in names(valors)) {
    text <- gsub(paste0("{", nom, "}"), as.character(valors[[nom]]), text, fixed = TRUE)
  }
  text
}

#' Validar un codi d'idioma (retorna "ca" si no és vàlid)
#'
#' @param idioma Codi d'idioma
#' @return Codi d'idioma vàlid
idioma_valid <- function(idioma) {
  idioma <- tolower(substr(as.character(idioma %||% "")[1], 1, 2))
  if (!is.na(idioma) && idioma %in% names(IDIOMES_UI)) idioma else "ca"
}

#' Idioma de la interfície a partir de la petició de la pàgina
#'
#' Ordre: paràmetre d'URL ?lang=xx, capçalera Accept-Language del navegador
#' i, si cap coincideix, català.
#'
#' @param req Petició de la pàgina (argument de la UI com a funció)
#' @return Codi d'idioma (ca, es, en)
idioma_peticio <- function(req) {
  # 1. Paràmetre d'URL
  params <- shiny::parseQueryString(req$QUERY_STRING %||% "")
  if (!is.null(params$lang)) return(idioma_valid(params$lang))

  # 2. Idiomes preferits del navegador, per ordre ("es-ES,es;q=0.9,en;q=0.8")
  accept <- req$HTTP_ACCEPT_LANGUAGE %||% ""
  preferits <- tolower(substr(trimws(sub(";.*", "", strsplit(accept, ",")[[1]])), 1, 2))
  trobat <- preferits[preferits %in% names(IDIOMES_UI)]
  if (length(trobat) > 0) return(trobat[1])

  "ca"
}

#' Script que passa l'idioma i el diccionari al navegador
#'
#' Defineix window.COMENTA_IDIOMA i window.COMENTA_I18N (per a
#' auto_interpret.js i el visor PDF) i envia l'idioma a la sessió de Shiny
#' com a input$idioma_ui.
#'
#' @param idioma Codi d'idioma
#' @return tag script
script_idioma <- function(idioma) {
  dicc <- utils::modifyList(llegir_i18n("ca"), llegir_i18n(idioma_valid(idioma)))
  json_dicc <- gsub("<", "\\u003c", as.character(jsonlite::toJSON(dicc, auto_unbox = TRUE)), fixed = TRUE)
  json_idioma <- as.character(jsonlite::toJSON(idioma, auto_unbox = TRUE))
  shiny::tags$script(shiny::HTML(sprintf(
    "window.COMENTA_IDIOMA = %s;
     window.COMENTA_I18N = %s;
     $(document).on('shiny:connected', function() { Shiny.setInputValue('idioma_ui', %s); });",
    json_idioma, json_dicc, json_idioma
  )))
}

#' Selector d'idioma (enllaços que recarreguen la pàgina amb ?lang=xx)
#'
#' @param idioma Idioma actual
#' @return tag div
selector_idioma <- function(idioma) {
  enllacos <- lapply(names(IDIOMES_UI), function(codi) {
    actiu <- codi == idioma
    shiny::tags$a(
      href = paste0("?lang=", codi),
      title = tr("canviar_idioma", idioma),
      style = paste0(
        "color: white; font-size: 12px; padding: 2px 8px; border-radius: 4px; text-decoration: none;",
        if (actiu) " background: rgba(255,255,255,0.3); font-weight: 700;" else " opacity: 0.75;"
      ),
      IDIOMES_UI[[codi]]
    )
  })
  shiny::tags$div(
    style = "display: flex; justify-content: flex-end; align-items: center; gap: 4px; margin-bottom: 12px;",
    shiny::tags$span(style = "color: white; font-size: 12px; margin-right: 4px;", "\U{1f310}"),
    enllacos
  )
}
