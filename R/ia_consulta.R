#' Consultes IA amb prompt lliure (Gemini / Ollama)
#'
#' Una sola via per a totes les accions: l'usuari escriu la instrucció i
#' el sistema hi afegeix un marc fix (rol, idioma i límit de paraules).

# Plantilles editables que la UI insereix al camp d'instrucció
PLANTILLES_IA <- list(
  consulta    = "Respon la consulta com a expert, de manera rigorosa i concisa.",
  resumir     = "Resumeix el contingut en un paràgraf clar i concís, destacant els resultats principals.",
  interpretar = "Interpreta científicament aquestes dades: valors destacats, patrons, possibles outliers i significat biològic.",
  analitzar   = "Fes una anàlisi estructurada: 1) descriptiva, 2) anomalies, 3) comparacions, 4) interpretació biològica, 5) limitacions.",
  recomanar   = "Proposa 2-4 passos següents concrets, aspectes a verificar i validacions o anàlisis addicionals."
)

# Plantilles en cada idioma de la interfície (ca = PLANTILLES_IA)
PLANTILLES_IA_I18N <- list(
  ca = PLANTILLES_IA,
  es = list(
    consulta    = "Responde la consulta como experto, de forma rigurosa y concisa.",
    resumir     = "Resume el contenido en un párrafo claro y conciso, destacando los resultados principales.",
    interpretar = "Interpreta científicamente estos datos: valores destacados, patrones, posibles outliers y significado biológico.",
    analitzar   = "Haz un análisis estructurado: 1) descriptivo, 2) anomalías, 3) comparaciones, 4) interpretación biológica, 5) limitaciones.",
    recomanar   = "Propón 2-4 pasos siguientes concretos, aspectos a verificar y validaciones o análisis adicionales."
  ),
  en = list(
    consulta    = "Answer the query as an expert, rigorously and concisely.",
    resumir     = "Summarise the content in a clear and concise paragraph, highlighting the main results.",
    interpretar = "Interpret these data scientifically: notable values, patterns, possible outliers and biological meaning.",
    analitzar   = "Provide a structured analysis: 1) descriptive, 2) anomalies, 3) comparisons, 4) biological interpretation, 5) limitations.",
    recomanar   = "Propose 2-4 concrete next steps, aspects to check and additional validations or analyses."
  )
)

#' Plantilles de prompts en l'idioma de la interfície
#'
#' @param idioma Codi d'idioma (ca, es, en)
#' @return Llista de plantilles (consulta, resumir, interpretar, analitzar, recomanar)
plantilles_ia <- function(idioma = "ca") {
  PLANTILLES_IA_I18N[[idioma]] %||% PLANTILLES_IA
}

# Nom de l'idioma per al prompt
nom_idioma <- function(idioma) {
  mapa <- list(catala = "català", espanyol = "español", angles = "English")
  mapa[[idioma]] %||% "català"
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
  plantilles_consulta <- vapply(PLANTILLES_IA_I18N, function(p) p$consulta, character(1))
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
    "Ets un expert en bioinformàtica i recerca sanitària.\n\n",
    "CONSULTA DE L'USUARI:\n", trimws(pregunta), "\n\n",
    "NORMES:\n",
    "- Respon NOMÉS en ", nom_idioma(idioma), ".\n",
    "- Màxim ", max_paraules, " paraules.\n",
    "- Sigues rigorós: si no n'estàs segur o no hi ha evidència clara, digues-ho.\n",
    "- No inventis referències, dades ni valors.\n\n",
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
    "Ets un expert en bioinformàtica i recerca sanitària.\n\n",
    "INSTRUCCIÓ DE L'USUARI:\n", trimws(instruccio), "\n\n",
    "NORMES:\n",
    "- Respon NOMÉS en ", nom_idioma(idioma), ".\n",
    "- Màxim ", max_paraules, " paraules.\n",
    "- Basa't només en el contingut proporcionat; si falta informació, digues-ho.\n\n",
    "CONTINGUT:\n", text, "\n\n",
    "RESPOSTA:"
  )
}

# Models Gemini de text amb ús gratuït (verificats 2026-11-30 amb clau d'AI Studio).
# Agrupats per al selector de la UI: etiqueta = valor.
# No inclosos (sense quota gratuïta, error 429): Pro, Gemini 4, Omni, 3.7-flash.
GEMINI_MODELS_GRATUITS <- list(
  "Flash (qualitat)" = c(
    "Flash (darrera versió)" = "gemini-flash-latest",
    "Gemini 3.8 Flash"       = "gemini-3.8-flash",
    "Gemini 3.6 Flash"       = "gemini-3.6-flash",
    "Gemini 3.5 Flash"       = "gemini-3.5-flash",
    "Gemini 3 Flash Preview" = "gemini-3-flash-preview"
  ),
  "Flash-Lite (ràpids)" = c(
    "Flash-Lite (darrera versió)"  = "gemini-flash-lite-latest",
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
    return(list(ok = FALSE, codi = codi, error = "Resposta buida (límit de tokens esgotat)"))
  }
  list(ok = TRUE, codi = codi, text = text)
}

# Crida a Gemini amb models de recanvi.
# model: el triat a la UI (es prova primer) o NULL/"auto" per a l'ordre automàtic.
# Retorna el text amb l'atribut "model" (el que ha respost).
cridar_gemini <- function(prompt, max_tokens, temperatura = 0.4, model = NULL) {
  # Clau llegida en temps d'execució (la UI fa Sys.setenv)
  api_key <- Sys.getenv("GEMINI_API_KEY")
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
    stop("Ollama no està disponible")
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

# Enviar un prompt al proveïdor triat
cridar_ia <- function(prompt, proveidor, model = NULL, max_tokens, temperatura = 0.4) {
  switch(proveidor,
    gemini = cridar_gemini(prompt, max_tokens, temperatura, model),
    ollama = structure(
      cridar_ollama(prompt, model %||% "qwen2.5:7b", max_tokens, temperatura),
      model = model %||% "qwen2.5:7b"
    ),
    stop("Proveïdor IA no reconegut: ", proveidor)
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
#' @return Text de resposta
consulta_ia <- function(text, instruccio, proveidor, model = NULL,
                        idioma = "catala", max_paraules = 200) {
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
  resposta <- cridar_ia(prompt, proveidor, model, tokens_per_paraules(max_paraules))
  # Retallar conservant quin model ha respost
  structure(limitar_paraules(as.character(resposta), max_paraules), model = attr(resposta, "model"))
}

#' Traduir text amb IA (sense límit de paraules)
#'
#' @param text Text a traduir
#' @param proveidor "gemini" o "ollama"
#' @param model Model d'Ollama
#' @param idioma_desti Idioma de destinació
#' @return Text traduït
traduir_ia <- function(text, proveidor, model = NULL, idioma_desti = "catala") {
  if (nchar(trimws(text)) < 2) stop("No hi ha text per traduir")
  prompt <- paste0(
    "Tradueix el text següent a ", nom_idioma(idioma_desti), ".\n",
    "Conserva la terminologia científica, els noms de gens, fàrmacs i unitats, ",
    "i el format (llistes, salts de línia). Retorna NOMÉS la traducció.\n\n",
    "TEXT:\n", text
  )
  # Tokens suficients: traducció ~ mateixa longitud que l'original
  max_tokens <- max(256, ceiling(nchar(text) / 2))
  cridar_ia(prompt, proveidor, model, max_tokens, temperatura = 0.2)
}
