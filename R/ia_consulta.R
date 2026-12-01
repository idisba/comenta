#' Consultes IA amb prompt lliure (Gemini / Ollama)
#'
#' Una sola via per a totes les accions: l'usuari escriu la instrucció i
#' el sistema hi afegeix un marc fix (rol, idioma i límit de paraules).

# Plantilles editables que la UI insereix al camp d'instrucció: són a
# inst/i18n/plantilles_ia.json (una llista per idioma, amb les mateixes claus:
# consulta, resumir, interpretar, analitzar, recomanar)

#' Plantilles de prompts en l'idioma de la interfície
#'
#' @param idioma Codi d'idioma (ca, es, en)
#' @return Llista de plantilles (consulta, resumir, interpretar, analitzar, recomanar)
plantilles_ia <- function(idioma = "ca") {
  totes <- llegir_i18n("plantilles_ia")
  totes[[idioma]] %||% totes$ca
}

# Nom de l'idioma per al prompt
nom_idioma <- function(idioma) {
  mapa <- list(catala = "catal\u{00e0}", espanyol = "espa\u{00f1}ol", angles = "English")
  mapa[[idioma]] %||% "catal\u{00e0}"
}

#' Detectar si és una consulta lliure (pregunta general, sense document)
#'
#' És consulta si falta el text o la instrucció, o si s'ha triat la plantilla
#' "consulta". En aquest cas la pregunta és el camp que tingui contingut.
#'
#' @param text Text a analitzar
#' @param instruccio Instrucció de l'usuari
#' @return TRUE si és una consulta lliure
es_consulta <- function(text, instruccio) {
  text <- trimws(text %||% "")
  instruccio <- trimws(instruccio %||% "")
  # La plantilla "consulta" compta en qualsevol idioma
  plantilles_consulta <- vapply(llegir_i18n("plantilles_ia"), function(p) p$consulta, character(1))
  text == "" || instruccio == "" || instruccio %in% plantilles_consulta
}

#' Prompt per a una consulta lliure (sense contingut de referència)
#'
#' @param pregunta Pregunta de l'usuari
#' @param idioma Idioma de la resposta
#' @param max_paraules Límit de paraules
#' @return Prompt en format text
construir_prompt_consulta <- function(pregunta, idioma = "catala", max_paraules = 200) {
  paste0(
    "Ets un expert en bioinform\u{00e0}tica i recerca sanit\u{00e0}ria.\n\n",
    "CONSULTA DE L'USUARI:\n", trimws(pregunta), "\n\n",
    "NORMES:\n",
    "- Respon NOM\u{00c9}S en ", nom_idioma(idioma), ".\n",
    "- M\u{00e0}xim ", max_paraules, " paraules.\n",
    "- Sigues rigor\u{00f3}s: si no n'est\u{00e0}s segur o no hi ha evid\u{00e8}ncia clara, digues-ho.\n",
    "- No inventis refer\u{00e8}ncies, dades ni valors.\n\n",
    "RESPOSTA:"
  )
}

#' Construir el prompt complet a partir de la instrucció de l'usuari
#'
#' @param text Contingut (text, taula, secció...)
#' @param instruccio Instrucció lliure de l'usuari
#' @param idioma Idioma de la resposta
#' @param max_paraules Límit de paraules
#' @return Prompt en format text
construir_prompt <- function(text, instruccio, idioma = "catala", max_paraules = 200) {
  paste0(
    "Ets un expert en bioinform\u{00e0}tica i recerca sanit\u{00e0}ria.\n\n",
    "INSTRUCCI\u{00d3} DE L'USUARI:\n", trimws(instruccio), "\n\n",
    "NORMES:\n",
    "- Respon NOM\u{00c9}S en ", nom_idioma(idioma), ".\n",
    "- M\u{00e0}xim ", max_paraules, " paraules.\n",
    "- Basa't nom\u{00e9}s en el contingut proporcionat; si falta informaci\u{00f3}, digues-ho.\n\n",
    "CONTINGUT:\n", text, "\n\n",
    "RESPOSTA:"
  )
}

# Models Gemini de text amb ús gratuït (verificats 2026-11-30 amb clau d'AI Studio).
# Agrupats per al selector de la UI: etiqueta = valor.
# No inclosos (sense quota gratuïta, error 429): Pro, Gemini 4, Omni, 3.7-flash.
GEMINI_MODELS_GRATUITS <- list(
  "Flash (qualitat)" = c(
    "Flash (darrera versi\u{00f3})" = "gemini-flash-latest",
    "Gemini 3.8 Flash"       = "gemini-3.8-flash",
    "Gemini 3.6 Flash"       = "gemini-3.6-flash",
    "Gemini 3.5 Flash"       = "gemini-3.5-flash",
    "Gemini 3 Flash Preview" = "gemini-3-flash-preview"
  ),
  "Flash-Lite (r\u{00e0}pids)" = c(
    "Flash-Lite (darrera versi\u{00f3})"  = "gemini-flash-lite-latest",
    "Gemini 3.5 Flash-Lite"        = "gemini-3.5-flash-lite",
    "Gemini 3.1 Flash-Lite"        = "gemini-3.1-flash-lite",
    "Gemini 3.1 Flash-Lite Preview" = "gemini-3.1-flash-lite-preview"
  ),
  "Gemma 4 (oberts, lents)" = c(
    "Gemma 4 31B"     = "gemma-4-31b-it",
    "Gemma 4 26B A4B" = "gemma-4-26b-a4b-it"
  )
)

# Ordre del mode automàtic. Si un model falla per saturació (503), quota (429),
# retirada (404) o timeout, es prova el següent. Àlies *-latest primer (no es
# retiren); 2.5 només funciona amb claus antigues; Gemma al final (lent).
GEMINI_MODELS <- c(
  "gemini-flash-latest",
  "gemini-flash-lite-latest",
  "gemini-3.8-flash",
  "gemini-3.6-flash",
  "gemini-3.5-flash",
  "gemini-3-flash-preview",
  "gemini-3.5-flash-lite",
  "gemini-3.1-flash-lite",
  "gemini-3.1-flash-lite-preview",
  "gemini-2.5-flash",
  "gemma-4-31b-it",
  "gemma-4-26b-a4b-it"
)

# Temps màxim d'espera per model (segons)
GEMINI_TIMEOUT <- 20

# Memòria del darrer model que ha respost (es prova primer la vegada següent)
.estat_gemini <- new.env(parent = emptyenv())
.estat_gemini$ultim_model <- ""

# Marge de tokens per al raonament intern dels models Gemini 2.5+
GEMINI_MARGE_RAONAMENT <- 2048L

# Una petició a un model concret. Retorna list(ok, codi, text/error)
peticio_gemini <- function(model, prompt, max_tokens, temperatura, api_key) {
  url <- paste0(GEMINI_ENDPOINT, "/models/", model, ":generateContent")
  body <- list(
    contents = list(list(parts = list(list(text = prompt)))),
    generationConfig = list(
      temperature = temperatura,
      maxOutputTokens = as.integer(max_tokens + GEMINI_MARGE_RAONAMENT)
    )
  )
  # Errors de xarxa/timeout -> codi 0 perquè es provi el model següent
  response <- tryCatch(
    httr::POST(
      url,
      body = jsonlite::toJSON(body, auto_unbox = TRUE),
      httr::add_headers(`x-goog-api-key` = api_key),
      httr::content_type_json(),
      encode = "raw",
      # Gemma és més lent: més temps d'espera
      httr::timeout(if (startsWith(model, "gemma")) 60 else GEMINI_TIMEOUT)
    ),
    error = function(e) e
  )
  if (inherits(response, "error")) {
    return(list(ok = FALSE, codi = 0, error = paste("sense resposta:", conditionMessage(response))))
  }
  codi <- httr::status_code(response)
  contingut <- httr::content(response, "text", encoding = "UTF-8")
  if (codi != 200) {
    missatge <- tryCatch(jsonlite::fromJSON(contingut)$error$message, error = function(e) contingut)
    return(list(ok = FALSE, codi = codi, error = missatge))
  }
  result <- jsonlite::fromJSON(contingut, simplifyVector = FALSE)
  if (length(result$candidates) == 0) {
    return(list(ok = FALSE, codi = codi, error = "Gemini no ha retornat resultats"))
  }
  # Unir les parts de text, descartant les de raonament intern
  parts <- result$candidates[[1]]$content$parts
  textos <- vapply(parts, function(p) if (isTRUE(p$thought)) "" else p$text %||% "", character(1))
  text <- trimws(paste(textos, collapse = ""))
  if (text == "") {
    return(list(ok = FALSE, codi = codi, error = "Resposta buida (l\u{00ed}mit de tokens esgotat)"))
  }
  list(ok = TRUE, codi = codi, text = text)
}

# Crida a Gemini amb models de recanvi.
# model: el triat a la UI (es prova primer) o NULL/"auto" per a l'ordre automàtic.
# Retorna el text amb l'atribut "model" (el que ha respost).
cridar_gemini <- function(prompt, max_tokens, temperatura = 0.4, model = NULL, api_key = NULL) {
  # Clau de l'usuari (passada per a cada crida); si no n'hi ha, la del servidor
  if (is.null(api_key) || api_key == "") api_key <- Sys.getenv("GEMINI_API_KEY")
  if (api_key == "") stop("Gemini API key no configurada")

  triat <- if (is.null(model) || model %in% c("", "auto")) "" else model
  models <- unique(c(triat, Sys.getenv("GEMINI_MODEL"), .estat_gemini$ultim_model, GEMINI_MODELS))
  models <- models[models != ""]
  errors <- character(0)

  for (m in models) {
    res <- peticio_gemini(m, prompt, max_tokens, temperatura, api_key)
    if (res$ok) {
      message("Gemini: resposta de ", m)
      .estat_gemini$ultim_model <- m
      return(structure(res$text, model = m))
    }
    errors <- c(errors, paste0(m, " (", res$codi, "): ", res$error))
    # Clau invàlida o petició incorrecta: no té sentit provar altres models
    if (res$codi %in% c(400, 401, 403)) break
  }
  stop("Cap model Gemini ha respost.\n", paste(errors, collapse = "\n"))
}

# Crida de baix nivell a Ollama
cridar_ollama <- function(prompt, model, max_tokens, temperatura = 0.4) {
  if (!ollama_disponible()) {
    stop("Ollama no est\u{00e0} disponible")
  }
  body <- list(
    model = model,
    prompt = prompt,
    stream = FALSE,
    options = list(temperature = temperatura, num_predict = as.integer(max_tokens))
  )
  response <- httr::POST(
    paste0(OLLAMA_ENDPOINT, "/api/generate"),
    body = jsonlite::toJSON(body, auto_unbox = TRUE),
    httr::content_type_json(),
    encode = "raw",
    httr::timeout(180)
  )
  if (httr::status_code(response) != 200) {
    stop("Error d'Ollama: ", httr::content(response, "text", encoding = "UTF-8"))
  }
  result <- jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = FALSE
  )
  if (is.null(result$response)) stop("Ollama no ha retornat resultats")
  trimws(result$response)
}

# --- Claude (Anthropic) -----------------------------------------------------
# R no té SDK oficial d'Anthropic: crida HTTP directa a la Messages API.

CLAUDE_ENDPOINT <- "https://api.anthropic.com/v1/messages"
CLAUDE_VERSIO_API <- "2026-10-21"

# Models de Claude que es poden triar a la UI (nom = etiqueta)
CLAUDE_MODELS <- c(
  "Claude Opus 5.5" = "claude-opus-5-5",
  "Claude Sonnet 5.5" = "claude-sonnet-5-5",
  "Claude Haiku 5.5" = "claude-haiku-5-5"
)

#' Crida a Claude (Anthropic Messages API)
#'
#' Fa servir la clau de l'usuari. No s'envia temperatura: la versió
#' 2026-10-21 de l'API la rebutja. En els models que ho admeten s'activen els
#' models de recanvi del servidor (si el model triat declina la petició).
#'
#' @param prompt Text del prompt
#' @param max_tokens Tokens de sortida desitjats
#' @param model Model de Claude (vegeu CLAUDE_MODELS)
#' @param api_key Clau de l'API d'Anthropic de l'usuari
#' @return Text amb l'atribut "model" (el model que ha respost)
cridar_claude <- function(prompt, max_tokens, model = NULL, api_key = NULL) {
  if (is.null(api_key) || api_key == "") stop("Falta la clau de l'API de Claude")
  model <- if (is.null(model) || model == "") "claude-opus-5-5" else model

  body <- list(
    model = model,
    # El raonament intern també compta: marge ampli perquè no es talli
    max_tokens = as.integer(max(16000, max_tokens)),
    messages = list(list(role = "user", content = prompt))
  )
  capcaleres <- c(
    `x-api-key` = api_key,
    `anthropic-version` = CLAUDE_VERSIO_API
  )
  # Recanvi automàtic al servidor si el model declina (no disponible a Haiku)
  if (model %in% c("claude-opus-5-5", "claude-sonnet-5-5")) {
    body$fallbacks <- "default"
    capcaleres <- c(capcaleres, `anthropic-beta` = "server-side-fallback-2026-07-01")
  }

  response <- tryCatch(
    httr::POST(
      CLAUDE_ENDPOINT,
      body = jsonlite::toJSON(body, auto_unbox = TRUE),
      httr::add_headers(.headers = capcaleres),
      httr::content_type_json(),
      encode = "raw",
      httr::timeout(180)
    ),
    error = function(e) stop("Sense resposta de Claude: ", conditionMessage(e))
  )
  codi <- httr::status_code(response)
  contingut <- httr::content(response, "text", encoding = "UTF-8")
  if (codi != 200) {
    missatge <- tryCatch(jsonlite::fromJSON(contingut)$error$message, error = function(e) contingut)
    stop("Error de Claude (", codi, "): ", missatge)
  }

  result <- jsonlite::fromJSON(contingut, simplifyVector = FALSE)
  if (identical(result$stop_reason, "refusal")) {
    stop("Claude ha declinat la petici\u{00f3}")
  }
  # Només els blocs de text (els de raonament intern no es mostren)
  textos <- vapply(result$content, function(b) if (identical(b$type, "text")) b$text %||% "" else "",
                   character(1))
  text <- trimws(paste(textos, collapse = ""))
  if (text == "") stop("Claude ha retornat una resposta buida")
  structure(text, model = result$model %||% model)
}

# --- OpenAI i serveis compatibles (Groq, OpenRouter, Mistral, DeepSeek...) ----

OPENAI_URL_BASE <- "https://api.openai.com/v1"

# Serveis amb API compatible amb OpenAI (nom = URL base)
SERVEIS_COMPATIBLES <- c(
  "Groq" = "https://api.groq.com/openai/v1",
  "OpenRouter" = "https://openrouter.ai/api/v1",
  "Mistral" = "https://api.mistral.ai/v1",
  "DeepSeek" = "https://api.deepseek.com/v1",
  "Grok (xAI)" = "https://api.x.ai/v1"
)

# Missatge d'error d'una resposta JSON (cada servei el posa en un lloc diferent)
missatge_error_api <- function(contingut) {
  dades <- tryCatch(jsonlite::fromJSON(contingut, simplifyVector = FALSE), error = function(e) NULL)
  if (is.null(dades)) return(contingut)
  # error pot ser un objecte (OpenAI, Groq) o directament un text (xAI)
  error <- dades$error
  missatge <- (if (is.list(error)) error$message) %||% (if (is.character(error)) error) %||%
    dades$message %||% dades$detail
  if (is.character(missatge) && length(missatge) == 1) missatge else contingut
}

#' Crida a una API compatible amb OpenAI (Chat Completions)
#'
#' Serveix per a OpenAI i per als serveis de SERVEIS_COMPATIBLES. No s'envia
#' temperatura (els models de raonament la rebutgen).
#'
#' @param prompt Text del prompt
#' @param max_tokens Tokens de sortida desitjats
#' @param model Identificador del model del servei
#' @param api_key Clau de l'API de l'usuari
#' @param url_base URL base de l'API (per defecte, OpenAI)
#' @return Text amb l'atribut "model"
cridar_openai <- function(prompt, max_tokens, model, api_key, url_base = OPENAI_URL_BASE) {
  if (is.null(api_key) || api_key == "") stop("Falta la clau de l'API")
  if (is.null(model) || model == "") stop("Falta el model")
  url_base <- sub("/+$", "", url_base %||% OPENAI_URL_BASE)

  body <- list(model = model, messages = list(list(role = "user", content = prompt)))
  if (url_base == OPENAI_URL_BASE) {
    # OpenAI: els models de raonament gasten tokens interns, cal marge
    body$max_completion_tokens <- as.integer(max(4000, max_tokens * 4))
  } else {
    body$max_tokens <- as.integer(max(1000, max_tokens * 2))
  }

  response <- tryCatch(
    httr::POST(
      paste0(url_base, "/chat/completions"),
      body = jsonlite::toJSON(body, auto_unbox = TRUE),
      httr::add_headers(Authorization = paste("Bearer", api_key)),
      httr::content_type_json(),
      encode = "raw",
      httr::timeout(180)
    ),
    error = function(e) stop("Sense resposta del servei: ", conditionMessage(e))
  )
  codi <- httr::status_code(response)
  contingut <- httr::content(response, "text", encoding = "UTF-8")
  if (codi != 200) {
    stop("Error del servei (", codi, "): ", missatge_error_api(contingut))
  }
  result <- jsonlite::fromJSON(contingut, simplifyVector = FALSE)
  text <- trimws(result$choices[[1]]$message$content %||% "")
  if (text == "") stop("El servei ha retornat una resposta buida")
  structure(text, model = result$model %||% model)
}

#' Models disponibles en una API compatible amb OpenAI
#'
#' @param api_key Clau de l'API de l'usuari
#' @param url_base URL base de l'API
#' @return Vector d'identificadors de model, ordenat
llistar_models_openai <- function(api_key, url_base = OPENAI_URL_BASE) {
  url_base <- sub("/+$", "", url_base %||% OPENAI_URL_BASE)
  response <- httr::GET(paste0(url_base, "/models"),
                        httr::add_headers(Authorization = paste("Bearer", api_key)),
                        httr::timeout(20))
  contingut <- httr::content(response, "text", encoding = "UTF-8")
  if (httr::status_code(response) != 200) {
    stop("Error (", httr::status_code(response), "): ", missatge_error_api(contingut))
  }
  dades <- jsonlite::fromJSON(contingut, simplifyVector = FALSE)$data
  sort(unique(vapply(dades, function(m) m$id %||% "", character(1))))
}

#' Enviar un prompt al proveïdor triat
#'
#' @param prompt Text del prompt
#' @param proveidor "gemini", "claude", "openai", "compatible" o "ollama"
#' @param model Model del proveïdor (NULL o "auto" = per defecte)
#' @param max_tokens Tokens de sortida desitjats
#' @param temperatura Temperatura (només Gemini i Ollama)
#' @param clau Clau de l'API de l'usuari
#' @param url_base URL base (proveïdor "compatible")
#' @return Text amb l'atribut "model"
cridar_ia <- function(prompt, proveidor, model = NULL, max_tokens, temperatura = 0.4,
                      clau = NULL, url_base = NULL) {
  switch(proveidor,
    gemini = cridar_gemini(prompt, max_tokens, temperatura, model, api_key = clau),
    claude = cridar_claude(prompt, max_tokens, model, api_key = clau),
    openai = cridar_openai(prompt, max_tokens, model, api_key = clau),
    compatible = cridar_openai(prompt, max_tokens, model, api_key = clau, url_base = url_base),
    ollama = structure(
      cridar_ollama(prompt, model %||% "qwen2.5:7b", max_tokens, temperatura),
      model = model %||% "qwen2.5:7b"
    ),
    stop("Prove\u{00ef}dor IA no reconegut: ", proveidor)
  )
}

#' Consulta IA amb instrucció lliure
#'
#' @param text Contingut a processar
#' @param instruccio Instrucció de l'usuari
#' @param proveidor "gemini" o "ollama"
#' @param model Model d'Ollama o de Gemini ("auto" o NULL = automàtic)
#' @param idioma Idioma de la resposta
#' @param max_paraules Límit de paraules (s'aplica també retallant)
#' @param clau Clau de l'API de l'usuari
#' @param url_base URL base (proveïdor "compatible")
#' @return Text de resposta
consulta_ia <- function(text, instruccio, proveidor, model = NULL,
                        idioma = "catala", max_paraules = 200, clau = NULL, url_base = NULL) {
  text <- trimws(text %||% "")
  instruccio <- trimws(instruccio %||% "")
  if (text == "" && instruccio == "") {
    stop("Escriu una consulta o un text a analitzar")
  }

  if (es_consulta(text, instruccio)) {
    # Consulta lliure: la pregunta és el text, o la instrucció si no hi ha text
    pregunta <- if (text != "") text else instruccio
    prompt <- construir_prompt_consulta(pregunta, idioma, max_paraules)
  } else {
    prompt <- construir_prompt(text, instruccio, idioma, max_paraules)
  }
  resposta <- cridar_ia(prompt, proveidor, model, tokens_per_paraules(max_paraules),
                        clau = clau, url_base = url_base)
  # Retallar conservant quin model ha respost
  structure(limitar_paraules(as.character(resposta), max_paraules), model = attr(resposta, "model"))
}

#' Traduir text amb IA (sense límit de paraules)
#'
#' @param text Text a traduir
#' @param proveidor "gemini" o "ollama"
#' @param model Model d'Ollama
#' @param idioma_desti Idioma de destinació
#' @param clau Clau de l'API de l'usuari
#' @param url_base URL base (proveïdor "compatible")
#' @return Text traduït
traduir_ia <- function(text, proveidor, model = NULL, idioma_desti = "catala",
                       clau = NULL, url_base = NULL) {
  if (nchar(trimws(text)) < 2) stop("No hi ha text per traduir")
  prompt <- paste0(
    "Tradueix el text seg\u{00fc}ent a ", nom_idioma(idioma_desti), ".\n",
    "Conserva la terminologia cient\u{00ed}fica, els noms de gens, f\u{00e0}rmacs i unitats, ",
    "i el format (llistes, salts de l\u{00ed}nia). Retorna NOM\u{00c9}S la traducci\u{00f3}.\n\n",
    "TEXT:\n", text
  )
  # Tokens suficients: traducció ~ mateixa longitud que l'original
  max_tokens <- max(256, ceiling(nchar(text) / 2))
  cridar_ia(prompt, proveidor, model, max_tokens, temperatura = 0.2,
            clau = clau, url_base = url_base)
}
