# IA per a gràfics ggplot (app de gràfics)
#
# - Peu de figura i text alternatiu a partir d'una descripció textual del
#   ggplot (etiquetes, capes, variables i resum de dades). No cal un model
#   de visió: funciona amb Gemini i amb Ollama.
# - Traducció de les etiquetes (títol, eixos, llegendes...) i aplicació al
#   gràfic, de manera que el PowerPoint surt ja traduït.
#
# Els prompts són en anglès (el codi del paquet ha de ser ASCII); l'idioma de
# la resposta s'indica a cada prompt.

#' Etiquetes de text d'un ggplot
#'
#' @param p Objecte ggplot
#' @return Llista amb nom (title, x, y, colour...) de les etiquetes no buides
etiquetes_ggplot <- function(p) {
  etiquetes <- if (exists("get_labs", envir = asNamespace("ggplot2"))) {
    suppressWarnings(suppressMessages(ggplot2::get_labs(p)))
  } else {
    p$labels
  }
  etiquetes <- etiquetes[setdiff(names(etiquetes), "alt")]
  es_text <- vapply(etiquetes, function(x) is.character(x) && length(x) == 1 && nzchar(trimws(x)),
                    logical(1))
  etiquetes[es_text]
}

#' Descripció textual d'un ggplot per a la IA
#'
#' @param p Objecte ggplot
#' @param max_nivells Màxim de categories que es llisten per variable
#' @return Text amb etiquetes, capes, variables (amb rang o categories) i facetes
descriure_ggplot <- function(p, max_nivells = 15) {
  linies <- character()

  etiquetes <- etiquetes_ggplot(p)
  if (length(etiquetes) > 0) {
    linies <- c(linies, "Labels:", paste0("- ", names(etiquetes), ": ", unlist(etiquetes)))
  }

  # Capes (tipus de geometria)
  capes <- vapply(p$layers, function(capa) class(capa$geom)[1], character(1))
  if (length(capes) > 0) {
    linies <- c(linies, paste0("Layers: ", paste(unique(sub("^Geom", "", capes)), collapse = ", ")))
  }

  # Variables assignades a estètiques, amb un resum de les dades
  dades <- if (is.data.frame(p$data)) p$data else NULL
  mapatge <- p$mapping
  for (capa in p$layers) mapatge <- utils::modifyList(as.list(mapatge), as.list(capa$mapping))
  if (length(mapatge) > 0) {
    linies <- c(linies, "Aesthetics:")
    for (estetica in names(mapatge)) {
      expressio <- rlang::as_label(mapatge[[estetica]])
      resum <- ""
      if (!is.null(dades)) {
        valors <- tryCatch(rlang::eval_tidy(mapatge[[estetica]], dades), error = function(e) NULL)
        if (is.numeric(valors) && length(valors) > 0) {
          resum <- sprintf(" (numeric, range %s to %s, mean %s)",
                           signif(min(valors, na.rm = TRUE), 3), signif(max(valors, na.rm = TRUE), 3),
                           signif(mean(valors, na.rm = TRUE), 3))
        } else if (!is.null(valors) && length(valors) > 0) {
          nivells <- unique(as.character(valors))
          resum <- paste0(" (categories: ", paste(utils::head(nivells, max_nivells), collapse = ", "),
                          if (length(nivells) > max_nivells) ", ..." else "", ")")
        }
      }
      linies <- c(linies, paste0("- ", estetica, " = ", expressio, resum))
    }
  }

  # Facetes
  facetes <- class(p$facet)[1]
  if (!identical(facetes, "FacetNull")) {
    vars_facetes <- tryCatch(names(c(p$facet$params$facets, p$facet$params$rows, p$facet$params$cols)),
                             error = function(e) character())
    linies <- c(linies, paste0("Facets: ", sub("^Facet", "", facetes),
                               if (length(vars_facetes) > 0) paste0(" by ", paste(vars_facetes, collapse = ", "))))
  }

  if (!is.null(dades)) linies <- c(linies, paste0("Observations: ", nrow(dades)))
  paste(linies, collapse = "\n")
}

#' Prompt per generar el peu de figura i el text alternatiu
#'
#' @param descripcio Text de descriure_ggplot()
#' @param idioma Idioma de la resposta (catala, espanyol, angles)
#' @return Prompt
prompt_peu_figura <- function(descripcio, idioma = "catala") {
  paste0(
    "You are an expert in scientific writing and data visualisation.\n",
    "Below is a description of a figure created with ggplot2 (labels, layers, ",
    "variables and a summary of the data).\n\n",
    "Write, in ", nom_idioma(idioma), ":\n",
    "1. caption: a figure caption in the style of a scientific article (2-4 sentences): ",
    "what is shown, the variables and groups, and the main pattern if it is evident. ",
    "Do not start with 'Figure 1'.\n",
    "2. alt_text: an alternative text for accessibility (1-2 sentences) that describes ",
    "the figure for someone who cannot see it.\n\n",
    "Rules: do not invent values, statistics or conclusions that are not supported by the description. ",
    "Use the variable names as they appear.\n",
    "Answer ONLY with a JSON object with the keys \"caption\" and \"alt_text\", without markdown.\n\n",
    "FIGURE DESCRIPTION:\n", descripcio, "\n\n",
    # Els models petits tendeixen a respondre en l'idioma del prompt (anglès)
    "IMPORTANT: the values of \"caption\" and \"alt_text\" MUST be written in ",
    nom_idioma(idioma), ", not in English (unless the language requested is English)."
  )
}

#' Prompt per traduir les etiquetes d'un ggplot
#'
#' @param etiquetes Llista de etiquetes_ggplot()
#' @param idioma_desti Idioma de destinació (catala, espanyol, angles)
#' @return Prompt
prompt_traduir_etiquetes <- function(etiquetes, idioma_desti = "angles") {
  paste0(
    "Translate the text labels of a scientific figure into ", nom_idioma(idioma_desti), ".\n",
    "Rules:\n",
    "- Keep the same JSON keys and return all of them.\n",
    "- Keep gene names, species, units, abbreviations, statistical symbols and code-like ",
    "variable names (for example factor(cyl), log2FC, p_adj) unchanged.\n",
    "- Keep the capitalisation style and keep it short (they are figure labels).\n",
    "Answer ONLY with the JSON object, without markdown.\n\n",
    as.character(jsonlite::toJSON(etiquetes, auto_unbox = TRUE))
  )
}

#' Llegir l'objecte JSON d'una resposta de la IA
#'
#' Accepta respostes amb text o blocs ```json al voltant.
#'
#' @param resposta Text retornat pel model
#' @return Llista amb el contingut del JSON, o NULL si no se'n troba cap de vàlid
llegir_json_ia <- function(resposta) {
  if (is.null(resposta) || !nzchar(resposta)) return(NULL)
  inici <- regexpr("{", resposta, fixed = TRUE)
  finals <- gregexpr("}", resposta, fixed = TRUE)[[1]]
  if (inici < 0 || finals[1] < 0) return(NULL)
  json <- substr(resposta, inici, max(finals))
  tryCatch(jsonlite::fromJSON(json, simplifyVector = FALSE), error = function(e) NULL)
}

#' Aplicar etiquetes noves a un ggplot
#'
#' Només s'apliquen les claus que ja eren al gràfic i que tenen text.
#'
#' @param p Objecte ggplot
#' @param noves Llista amb nom (title, x, y, colour...) de les etiquetes noves
#' @return Objecte ggplot amb les etiquetes canviades
aplicar_etiquetes <- function(p, noves) {
  originals <- etiquetes_ggplot(p)
  valides <- noves[intersect(names(noves), names(originals))]
  valides <- valides[vapply(valides, function(x) is.character(x) && length(x) == 1 && nzchar(x),
                            logical(1))]
  if (length(valides) == 0) return(p)
  p + do.call(ggplot2::labs, valides)
}
