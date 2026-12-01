# ============================================================
# Helper per integrar Google Gemini a AnotaR PDF
# ============================================================

library(httr)
library(jsonlite)

# Configuració
# La clau NO es desa com a constant: es llegiria en instal·lar el paquet i
# quedaria guardada dins dels fitxers instal·lats. Es llegeix a cada crida.
gemini_api_key <- function() {
  Sys.getenv("GEMINI_API_KEY")
}
GEMINI_MODEL <- "gemini-flash-latest"  # Àlies al Flash vigent (no es retira)
GEMINI_ENDPOINT <- "https://generativelanguage.googleapis.com/v1beta"

#' Verificar si Gemini està configurat
#'
#' @return TRUE si l'API key està configurada
gemini_disponible <- function() {
  nzchar(gemini_api_key())
}

#' Resumir text amb Gemini
#'
#' @param text Text a resumir
#' @param max_paraules Nombre màxim de paraules del resum
#' @param idioma Idioma del resum (catala, espanyol, angles)
#' @return Text resumit
resumir_text_gemini <- function(text, max_paraules = 200, idioma = "catala") {

  if (!gemini_disponible()) {
    stop("Gemini API key no configurada. Afegeix GEMINI_API_KEY al .Renviron")
  }

  if (nchar(text) < 100) {
    stop("Text massa curt per resumir (m\u{00ed}nim 100 car\u{00e0}cters)")
  }

  # Construir prompt segons idioma
  idioma_map <- list(
    catala = "catal\u{00e0}",
    espanyol = "espa\u{00f1}ol",
    angles = "English"
  )

  idioma_text <- idioma_map[[idioma]] %||% "catal\u{00e0}"

  prompt <- paste0(
    "Resumeix aquest fragment cient\u{00ed}fic en m\u{00e0}xim ", max_paraules, " paraules.\n",
    "IMPORTANT: Respon NOM\u{00c9}S en ", idioma_text, ".\n",
    "Format: Par\u{00e0}graf \u{00fa}nic, clar i conc\u{00ed}s.\n\n",
    "TEXT A RESUMIR:\n", text
  )

  # URL de l'API
  url <- paste0(
    GEMINI_ENDPOINT, "/models/", GEMINI_MODEL,
    ":generateContent?key=", gemini_api_key()
  )

  # Cos de la petició
  body <- list(
    contents = list(
      list(
        parts = list(
          list(text = prompt)
        )
      )
    ),
    generationConfig = list(
      temperature = 0.3,  # Més determinístic
      maxOutputTokens = tokens_per_paraules(max_paraules),
      topP = 0.8,
      topK = 10
    )
  )

  # Fer la petició
  response <- tryCatch({
    httr::POST(
      url,
      body = jsonlite::toJSON(body, auto_unbox = TRUE),
      httr::content_type_json(),
      encode = "raw",
      httr::timeout(30)
    )
  }, error = function(e) {
    stop(paste("Error de connexi\u{00f3} amb Gemini:", e$message))
  })

  # Comprovar status
  if (httr::status_code(response) != 200) {
    error_content <- httr::content(response, "text", encoding = "UTF-8")
    stop(paste("Error de Gemini API:", error_content))
  }

  # Parsejar resposta
  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = FALSE
  )

  # Extreure text
  if (is.null(result$candidates) || length(result$candidates) == 0) {
    stop("Gemini no ha retornat resultats")
  }

  text_resum <- result$candidates[[1]]$content$parts[[1]]$text

  return(limitar_paraules(text_resum, max_paraules))
}

#' Extreure conceptes clau d'un text
#'
#' @param text Text científic
#' @param num_conceptes Nombre de conceptes a extreure
#' @return Vector de conceptes clau
extreure_conceptes_gemini <- function(text, num_conceptes = 5) {

  if (!gemini_disponible()) {
    stop("Gemini API key no configurada")
  }

  prompt <- paste0(
    "Extreu els ", num_conceptes, " conceptes clau m\u{00e9}s importants d'aquest text cient\u{00ed}fic.\n",
    "Respon NOM\u{00c9}S amb una llista separada per comes, sense numeraci\u{00f3}.\n",
    "Exemple: diabetes mellitus, glucosa, insulina, hemoglobina glicada\n\n",
    "TEXT:\n", text
  )

  url <- paste0(
    GEMINI_ENDPOINT, "/models/", GEMINI_MODEL,
    ":generateContent?key=", gemini_api_key()
  )

  body <- list(
    contents = list(
      list(parts = list(list(text = prompt)))
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw"
  )

  if (httr::status_code(response) != 200) {
    stop("Error cridant Gemini API")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8")
  )

  text_conceptes <- result$candidates[[1]]$content$parts[[1]]$text

  # Parsejar llista
  conceptes <- strsplit(text_conceptes, ",")[[1]]
  conceptes <- trimws(conceptes)

  return(conceptes)
}

#' Traduir text amb Gemini
#'
#' @param text Text a traduir
#' @param idioma_desti Idioma destí (catala, espanyol, angles)
#' @return Text traduït
traduir_gemini <- function(text, idioma_desti = "angles") {

  if (!gemini_disponible()) {
    stop("Gemini API key no configurada")
  }

  idioma_map <- list(
    catala = "catal\u{00e0}",
    espanyol = "espa\u{00f1}ol",
    angles = "English"
  )

  idioma <- idioma_map[[idioma_desti]] %||% "English"

  prompt <- paste0(
    "Tradueix aquest text cient\u{00ed}fic a ", idioma, ".\n",
    "Mant\u{00e9} la terminologia t\u{00e8}cnica.\n\n",
    "TEXT:\n", text
  )

  url <- paste0(
    GEMINI_ENDPOINT, "/models/", GEMINI_MODEL,
    ":generateContent?key=", gemini_api_key()
  )

  body <- list(
    contents = list(
      list(parts = list(list(text = prompt)))
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw"
  )

  if (httr::status_code(response) != 200) {
    stop("Error cridant Gemini API")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8")
  )

  return(result$candidates[[1]]$content$parts[[1]]$text)
}

#' Interpretar resultats científics amb Gemini
#'
#' @param text Text o dades a interpretar (taula, resultats, gràfic)
#' @param tipus Tipus de dades ("taula", "grafic", "resultats", "general")
#' @param idioma Idioma de la interpretació
#' @param max_paraules Màxim de paraules de la resposta
#' @return Interpretació detallada
interpretar_resultats_gemini <- function(text, tipus = "general", idioma = "catala", max_paraules = 200) {

  if (!gemini_disponible()) {
    stop("Gemini API key no configurada")
  }

  if (nchar(text) < 20) {
    stop("Text massa curt per interpretar (m\u{00ed}nim 20 car\u{00e0}cters)")
  }

  idioma_map <- list(
    catala = "catal\u{00e0}",
    espanyol = "espa\u{00f1}ol",
    angles = "English"
  )
  idioma_text <- idioma_map[[idioma]] %||% "catal\u{00e0}"

  # Prompts especialitzats segons tipus
  tipus_prompts <- list(
    taula = "Analitza aquesta taula de resultats cient\u{00ed}fics. Identifica:\n1. Valors destacats (normals vs an\u{00f2}mals)\n2. Patrons o tend\u{00e8}ncies\n3. Possibles problemes o outliers\n4. Significat biol\u{00f2}gic/cient\u{00ed}fic",
    grafic = "Interpreta aquest gr\u{00e0}fic o les seves dades. Identifica:\n1. Patr\u{00f3} general (tend\u{00e8}ncia, distribuci\u{00f3})\n2. Punts destacats o anomalies\n3. Implicacions cient\u{00ed}fiques\n4. Possibles explicacions biol\u{00f2}giques",
    resultats = "Interpreta aquests resultats cient\u{00ed}fics. Identifica:\n1. Resultats clau principals\n2. Significaci\u{00f3} estad\u{00ed}stica i biol\u{00f2}gica\n3. Implicacions per a la hip\u{00f2}tesi\n4. Limitacions observades",
    general = "Interpreta cient\u{00ed}ficament aquestes dades. Identifica aspectes clau, patrons, i significat."
  )

  prompt_base <- tipus_prompts[[tipus]] %||% tipus_prompts[["general"]]

  prompt <- paste0(
    "Ets un expert bioinform\u{00e0}tic. ", prompt_base, "\n\n",
    "IMPORTANT:\n",
    "- Respon en ", idioma_text, "\n",
    "- Usa emojis per claritat: \u{2705} (positiu), \u{26a0}\u{fe0f} (atenci\u{00f3}), \U{1f4ca} (dades), \U{1f52c} (cient\u{00ed}fic), \U{1f4a1} (recomanaci\u{00f3})\n",
    "- Sigues conc\u{00ed}s per\u{00f2} prec\u{00ed}s (m\u{00e0}x ", max_paraules, " paraules)\n",
    "- Centra't en all\u{00f2} cient\u{00ed}ficament rellevant\n\n",
    "DADES A INTERPRETAR:\n", text, "\n\n",
    "INTERPRETACI\u{00d3}:"
  )

  url <- paste0(
    GEMINI_ENDPOINT, "/models/", GEMINI_MODEL,
    ":generateContent?key=", gemini_api_key()
  )

  body <- list(
    contents = list(
      list(parts = list(list(text = prompt)))
    ),
    generationConfig = list(
      temperature = 0.4,
      maxOutputTokens = tokens_per_paraules(max_paraules),
      topP = 0.9
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(30)
  )

  if (httr::status_code(response) != 200) {
    stop("Error cridant Gemini API")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8")
  )

  return(limitar_paraules(result$candidates[[1]]$content$parts[[1]]$text, max_paraules))
}

#' Analitzar dades amb Gemini (anàlisi més profunda)
#'
#' @param text Dades a analitzar
#' @param context Context addicional (opcional)
#' @param idioma Idioma de l'anàlisi
#' @param max_paraules Màxim de paraules de la resposta
#' @return Anàlisi detallada
analitzar_dades_gemini <- function(text, context = "", idioma = "catala", max_paraules = 300) {

  if (!gemini_disponible()) {
    stop("Gemini API key no configurada")
  }

  if (nchar(text) < 20) {
    stop("Text massa curt per analitzar")
  }

  idioma_map <- list(
    catala = "catal\u{00e0}",
    espanyol = "espa\u{00f1}ol",
    angles = "English"
  )
  idioma_text <- idioma_map[[idioma]] %||% "catal\u{00e0}"

  context_text <- if (context != "") paste0("\n\nCONTEXT ADDICIONAL:\n", context) else ""

  prompt <- paste0(
    "Ets un bioinform\u{00e0}tic expert en an\u{00e0}lisi de dades. Analitza aquestes dades en profunditat:\n\n",
    "TASQUES:\n",
    "1. \U{1f4ca} An\u{00e0}lisi descriptiva: Resumeix les dades principals\n",
    "2. \U{1f50d} Detecci\u{00f3} d'anomalies: Identifica outliers o valors sospitosos\n",
    "3. \U{1f4c8} Comparacions: Compara valors entre si (si aplicable)\n",
    "4. \U{1f52c} Interpretaci\u{00f3} biol\u{00f2}gica: Qu\u{00e8} signifiquen aquestes dades?\n",
    "5. \u{26a0}\u{fe0f} Possibles problemes: Errors, biaixos, o limitacions\n\n",
    "IMPORTANT:\n",
    "- Respon en ", idioma_text, "\n",
    "- Sigues sistem\u{00e0}tic i estructurat\n",
    "- M\u{00e0}xim ", max_paraules, " paraules\n",
    "- Inclou valors espec\u{00ed}fics quan sigui rellevant\n",
    context_text, "\n\n",
    "DADES A ANALITZAR:\n", text, "\n\n",
    "AN\u{00c0}LISI:"
  )

  url <- paste0(
    GEMINI_ENDPOINT, "/models/", GEMINI_MODEL,
    ":generateContent?key=", gemini_api_key()
  )

  body <- list(
    contents = list(
      list(parts = list(list(text = prompt)))
    ),
    generationConfig = list(
      temperature = 0.3,
      maxOutputTokens = tokens_per_paraules(max_paraules),
      topP = 0.85
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(40)
  )

  if (httr::status_code(response) != 200) {
    stop("Error cridant Gemini API")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8")
  )

  return(limitar_paraules(result$candidates[[1]]$content$parts[[1]]$text, max_paraules))
}

#' Obtenir recomanacions pràctiques amb Gemini
#'
#' @param text Resultats o situació a analitzar
#' @param idioma Idioma de les recomanacions
#' @param max_paraules Màxim de paraules de la resposta
#' @return Recomanacions pràctiques
recomanacions_gemini <- function(text, idioma = "catala", max_paraules = 250) {

  if (!gemini_disponible()) {
    stop("Gemini API key no configurada")
  }

  if (nchar(text) < 20) {
    stop("Text massa curt per generar recomanacions")
  }

  idioma_map <- list(
    catala = "catal\u{00e0}",
    espanyol = "espa\u{00f1}ol",
    angles = "English"
  )
  idioma_text <- idioma_map[[idioma]] %||% "catal\u{00e0}"

  prompt <- paste0(
    "Ets un assessor bioinform\u{00e0}tic expert. Basant-te en aquests resultats, proporciona recomanacions pr\u{00e0}ctiques:\n\n",
    "ESTRUCTURA DE LA RESPOSTA:\n",
    "1. \U{1f4a1} Pr\u{00f2}xims passos recomanats (2-4 accions concretes)\n",
    "2. \u{26a0}\u{fe0f} Aspectes a vigilar o verificar\n",
    "3. \U{1f52c} An\u{00e0}lisis o validacions addicionals suggerides\n",
    "4. \U{1f4cb} Consideracions pr\u{00e0}ctiques\n\n",
    "IMPORTANT:\n",
    "- Respon en ", idioma_text, "\n",
    "- Sigues concret i accionable (no gen\u{00e8}ric)\n",
    "- Prioritza per import\u{00e0}ncia\n",
    "- M\u{00e0}xim ", max_paraules, " paraules\n",
    "- Si detectes problemes cr\u{00ed}tics, marca'ls amb \u{26a0}\u{fe0f} o \u{274c}\n\n",
    "RESULTATS/SITUACI\u{00d3}:\n", text, "\n\n",
    "RECOMANACIONS:"
  )

  url <- paste0(
    GEMINI_ENDPOINT, "/models/", GEMINI_MODEL,
    ":generateContent?key=", gemini_api_key()
  )

  body <- list(
    contents = list(
      list(parts = list(list(text = prompt)))
    ),
    generationConfig = list(
      temperature = 0.5,
      maxOutputTokens = tokens_per_paraules(max_paraules),
      topP = 0.9
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(35)
  )

  if (httr::status_code(response) != 200) {
    stop("Error cridant Gemini API")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8")
  )

  return(limitar_paraules(result$candidates[[1]]$content$parts[[1]]$text, max_paraules))
}

#' Obtenir informació d'ús de Gemini
#'
#' @return Missatge amb estat de configuració
gemini_info <- function() {
  if (gemini_disponible()) {
    return(paste0(
      "\u{2705} Gemini configurat correctament\n",
      "Model: ", GEMINI_MODEL, "\n",
      "Quota gratu\u{00ef}ta: 60 req/min, 1500 req/dia, 1M tokens/mes\n",
      "Cost estimat: 0\u{20ac} (dins quota gratu\u{00ef}ta)"
    ))
  } else {
    return(paste0(
      "\u{274c} Gemini NO configurat\n\n",
      "Per configurar:\n",
      "1. Ves a https://makersuite.google.com/app/apikey\n",
      "2. Crea una API key (gratu\u{00ef}t, no cal targeta)\n",
      "3. Afegeix a ~/.Renviron:\n",
      "   GEMINI_API_KEY=la_teva_clau\n",
      "4. Reinicia R/Shiny"
    ))
  }
}

# Exportar funcions
# (No cal export explícit si es fa source() a l'app)
