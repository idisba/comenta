# ============================================================
# Helper per integrar Ollama local a AnotaR PDF
# ============================================================

library(httr)
library(jsonlite)

# Configuració
OLLAMA_ENDPOINT <- Sys.getenv("OLLAMA_ENDPOINT", "http://localhost:11434")

#' Verificar si Ollama està disponible
#'
#' @return TRUE si Ollama està executant-se
ollama_disponible <- function() {
  tryCatch({
    response <- httr::GET(
      paste0(OLLAMA_ENDPOINT, "/api/tags"),
      httr::timeout(2)
    )
    return(httr::status_code(response) == 200)
  }, error = function(e) {
    return(FALSE)
  })
}

#' Llistar models disponibles a Ollama
#'
#' @return Vector de noms de models
ollama_llistar_models <- function() {
  if (!ollama_disponible()) {
    return(character(0))
  }

  tryCatch({
    response <- httr::GET(
      paste0(OLLAMA_ENDPOINT, "/api/tags"),
      httr::timeout(5)
    )

    if (httr::status_code(response) != 200) {
      return(character(0))
    }

    result <- jsonlite::fromJSON(
      httr::content(response, "text", encoding = "UTF-8")
    )

    if (!is.null(result$models) && length(result$models) > 0) {
      return(result$models$name)
    }

    return(character(0))

  }, error = function(e) {
    return(character(0))
  })
}

#' Resumir text amb Ollama
#'
#' @param text Text a resumir
#' @param model Model d'Ollama a usar (ex: "qwen2.5:7b")
#' @param max_paraules Nombre màxim de paraules del resum
#' @param idioma Idioma del resum (catala, espanyol, angles)
#' @return Text resumit
resumir_text_ollama <- function(text, model = "qwen2.5:7b", max_paraules = 200, idioma = "catala") {

  if (!ollama_disponible()) {
    stop("Ollama no est\u{00e0} disponible. Verifica que el servei est\u{00e0} executant-se.")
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
    "TEXT A RESUMIR:\n", text, "\n\n",
    "RESUM:"
  )

  # URL de l'API
  url <- paste0(OLLAMA_ENDPOINT, "/api/generate")

  # Cos de la petició
  body <- list(
    model = model,
    prompt = prompt,
    stream = FALSE,
    options = list(
      temperature = 0.3,
      num_predict = tokens_per_paraules(max_paraules)
    )
  )

  # Fer la petició
  response <- tryCatch({
    httr::POST(
      url,
      body = jsonlite::toJSON(body, auto_unbox = TRUE),
      httr::content_type_json(),
      encode = "raw",
      httr::timeout(120)  # Ollama pot trigar
    )
  }, error = function(e) {
    stop(paste("Error de connexi\u{00f3} amb Ollama:", e$message))
  })

  # Comprovar status
  if (httr::status_code(response) != 200) {
    error_content <- httr::content(response, "text", encoding = "UTF-8")
    stop(paste("Error de Ollama:", error_content))
  }

  # Parsejar resposta
  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = FALSE
  )

  # Extreure text
  if (is.null(result$response)) {
    stop("Ollama no ha retornat resultats")
  }

  text_resum <- trimws(result$response)

  return(limitar_paraules(text_resum, max_paraules))
}

#' Interpretar resultats científics amb Ollama
#'
#' @param text Text o dades a interpretar
#' @param model Model d'Ollama a usar
#' @param tipus Tipus de dades ("taula", "grafic", "resultats", "general")
#' @param idioma Idioma de la interpretació
#' @param max_paraules Màxim de paraules de la resposta
#' @return Interpretació detallada
interpretar_resultats_ollama <- function(text, model = "qwen2.5:7b", tipus = "general", idioma = "catala", max_paraules = 200) {

  if (!ollama_disponible()) {
    stop("Ollama no est\u{00e0} disponible")
  }

  if (nchar(text) < 20) {
    stop("Text massa curt per interpretar")
  }

  idioma_map <- list(
    catala = "catal\u{00e0}",
    espanyol = "espa\u{00f1}ol",
    angles = "English"
  )
  idioma_text <- idioma_map[[idioma]] %||% "catal\u{00e0}"

  tipus_prompts <- list(
    taula = "Analitza aquesta taula de resultats cient\u{00ed}fics. Identifica valors destacats, patrons, possibles problemes i significat biol\u{00f2}gic.",
    grafic = "Interpreta aquest gr\u{00e0}fic. Identifica el patr\u{00f3} general, punts destacats, implicacions cient\u{00ed}fiques i possibles explicacions.",
    resultats = "Interpreta aquests resultats cient\u{00ed}fics. Identifica resultats clau, significaci\u{00f3} estad\u{00ed}stica i biol\u{00f2}gica, i implicacions.",
    general = "Interpreta cient\u{00ed}ficament aquestes dades. Identifica aspectes clau i significat."
  )

  prompt_base <- tipus_prompts[[tipus]] %||% tipus_prompts[["general"]]

  prompt <- paste0(
    "Ets un expert bioinform\u{00e0}tic. ", prompt_base, "\n\n",
    "IMPORTANT: Respon en ", idioma_text, ".\n",
    "Usa emojis: \u{2705} (positiu), \u{26a0}\u{fe0f} (atenci\u{00f3}), \U{1f4ca} (dades), \U{1f52c} (cient\u{00ed}fic), \U{1f4a1} (recomanaci\u{00f3}).\n",
    "M\u{00e0}xim ", max_paraules, " paraules, conc\u{00ed}s i prec\u{00ed}s.\n\n",
    "DADES:\n", text, "\n\n",
    "INTERPRETACI\u{00d3}:"
  )

  url <- paste0(OLLAMA_ENDPOINT, "/api/generate")

  body <- list(
    model = model,
    prompt = prompt,
    stream = FALSE,
    options = list(
      temperature = 0.4,
      num_predict = tokens_per_paraules(max_paraules)
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(120)
  )

  if (httr::status_code(response) != 200) {
    stop("Error de Ollama")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = FALSE
  )

  return(limitar_paraules(trimws(result$response), max_paraules))
}

#' Analitzar dades amb Ollama
#'
#' @param text Dades a analitzar
#' @param model Model d'Ollama
#' @param context Context addicional
#' @param idioma Idioma
#' @param max_paraules Màxim de paraules de la resposta
#' @return Anàlisi detallada
analitzar_dades_ollama <- function(text, model = "qwen2.5:7b", context = "", idioma = "catala", max_paraules = 300) {

  if (!ollama_disponible()) {
    stop("Ollama no est\u{00e0} disponible")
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

  context_text <- if (context != "") paste0("\nCONTEXT: ", context) else ""

  prompt <- paste0(
    "Ets un bioinform\u{00e0}tic expert. Analitza aquestes dades:\n\n",
    "1. \U{1f4ca} Resum dades principals\n",
    "2. \U{1f50d} Anomalies o outliers\n",
    "3. \U{1f4c8} Comparacions\n",
    "4. \U{1f52c} Interpretaci\u{00f3} biol\u{00f2}gica\n",
    "5. \u{26a0}\u{fe0f} Possibles problemes\n\n",
    "Respon en ", idioma_text, ". M\u{00e0}xim ", max_paraules, " paraules.\n",
    context_text, "\n\n",
    "DADES:\n", text, "\n\n",
    "AN\u{00c0}LISI:"
  )

  url <- paste0(OLLAMA_ENDPOINT, "/api/generate")

  body <- list(
    model = model,
    prompt = prompt,
    stream = FALSE,
    options = list(
      temperature = 0.3,
      num_predict = tokens_per_paraules(max_paraules)
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(150)
  )

  if (httr::status_code(response) != 200) {
    stop("Error de Ollama")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = FALSE
  )

  return(limitar_paraules(trimws(result$response), max_paraules))
}

#' Obtenir recomanacions pràctiques amb Ollama
#'
#' @param text Resultats a analitzar
#' @param model Model d'Ollama
#' @param idioma Idioma
#' @param max_paraules Màxim de paraules de la resposta
#' @return Recomanacions
recomanacions_ollama <- function(text, model = "qwen2.5:7b", idioma = "catala", max_paraules = 250) {

  if (!ollama_disponible()) {
    stop("Ollama no est\u{00e0} disponible")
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
    "Ets un assessor bioinform\u{00e0}tic. Basant-te en aquests resultats, proporciona recomanacions:\n\n",
    "1. \U{1f4a1} Pr\u{00f2}xims passos (2-4 accions concretes)\n",
    "2. \u{26a0}\u{fe0f} Aspectes a verificar\n",
    "3. \U{1f52c} An\u{00e0}lisis addicionals suggerides\n",
    "4. \U{1f4cb} Consideracions pr\u{00e0}ctiques\n\n",
    "Respon en ", idioma_text, ". Sigues concret i accionable. M\u{00e0}xim ", max_paraules, " paraules.\n\n",
    "RESULTATS:\n", text, "\n\n",
    "RECOMANACIONS:"
  )

  url <- paste0(OLLAMA_ENDPOINT, "/api/generate")

  body <- list(
    model = model,
    prompt = prompt,
    stream = FALSE,
    options = list(
      temperature = 0.5,
      num_predict = tokens_per_paraules(max_paraules)
    )
  )

  response <- httr::POST(
    url,
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(140)
  )

  if (httr::status_code(response) != 200) {
    stop("Error de Ollama")
  }

  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = FALSE
  )

  return(limitar_paraules(trimws(result$response), max_paraules))
}

#' Obtenir informació d'Ollama
#'
#' @return Missatge amb estat de configuració
ollama_info <- function() {
  if (ollama_disponible()) {
    models <- ollama_llistar_models()

    if (length(models) > 0) {
      return(paste0(
        "\u{2705} Ollama disponible\n",
        "Endpoint: ", OLLAMA_ENDPOINT, "\n",
        "Models instal\u{00b7}lats: ", length(models), "\n",
        "Models: ", paste(head(models, 5), collapse = ", "),
        if(length(models) > 5) "..." else "", "\n",
        "Cost: 0\u{20ac} (100% local)\n",
        "Privacitat: Total (no surt del servidor)"
      ))
    } else {
      return(paste0(
        "\u{26a0}\u{fe0f} Ollama disponible per\u{00f2} sense models\n",
        "Instal\u{00b7}la un model:\n",
        "  ollama pull qwen2.5:7b\n",
        "  ollama pull mistral:latest"
      ))
    }
  } else {
    return(paste0(
      "\u{274c} Ollama NO disponible\n\n",
      "Verifica que el servei est\u{00e0} executant-se:\n",
      "  sudo systemctl status ollama\n",
      "O inicia'l:\n",
      "  ollama serve"
    ))
  }
}

#' Obtenir model recomanat
#'
#' @return Nom del millor model disponible
ollama_model_recomanat <- function() {
  models <- ollama_llistar_models()

  if (length(models) == 0) {
    return(NULL)
  }

  # Prioritats (models més adequats per resumir text científic)
  preferits <- c(
    "qwen2.5:7b",
    "qwen2.5-coder:7b",
    "mistral:latest",
    "dolphin3:8b",
    "qwen:4b"
  )

  # Buscar primer model preferit disponible
  for (model in preferits) {
    if (model %in% models) {
      return(model)
    }
  }

  # Si no, retornar el primer disponible
  return(models[1])
}
