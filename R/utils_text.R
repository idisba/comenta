#' Limitar un text a un nombre màxim de paraules
#'
#' Els LLM no respecten estrictament el límit indicat al prompt. Aquesta
#' funció garanteix el límit: retalla a `max_paraules` i, si és possible,
#' acaba al final de l'última frase completa.
#'
#' @param text Text generat pel model
#' @param max_paraules Nombre màxim de paraules
#' @return Text amb com a màxim `max_paraules` paraules
limitar_paraules <- function(text, max_paraules) {
  # Sense límit vàlid: retornar el text tal qual
  if (is.null(text) || is.null(max_paraules) || is.na(max_paraules) || max_paraules < 1) {
    return(text)
  }

  # Separar paraules conservant els salts de línia (format amb llistes)
  tokens <- regmatches(text, gregexpr("\\S+\\s*", text))[[1]]
  if (length(tokens) <= max_paraules) return(text)

  retallat <- paste(tokens[seq_len(max_paraules)], collapse = "")

  # Intentar acabar en final de frase si es conserva >= 60% del text
  finals <- gregexpr("[.!?](\\s|$)", retallat)[[1]]
  if (finals[1] != -1) {
    ultim_final <- max(finals)
    candidat <- substr(retallat, 1, ultim_final)
    n_candidat <- length(strsplit(trimws(candidat), "\\s+")[[1]])
    if (n_candidat >= 0.6 * max_paraules) return(trimws(candidat))
  }

  paste0(trimws(retallat), "\u{2026}")
}

#' Nombre de tokens de sortida per a un límit de paraules
#'
#' Català/castellà amb emojis: ~1.6-2 tokens/paraula. Es deixa marge perquè
#' el model acabi la frase; el límit real l'aplica `limitar_paraules()`.
#'
#' @param max_paraules Nombre màxim de paraules
#' @return Enter amb el nombre de tokens
tokens_per_paraules <- function(max_paraules) {
  as.integer(ceiling(max_paraules * 3) + 50)
}
