#' Executar aplicació col·laborativa d'anotació
#'
#' Llança l'aplicació Shiny per anotació col·laborativa de documents
#' amb base de dades SQLite i suport d'IA (Gemini/Ollama).
#'
#' @param port Port on executar l'aplicació (per defecte aleatori)
#' @param launch.browser Si obrir automàticament el navegador (TRUE per defecte)
#'
#' @export
#' @examples
#' \dontrun{
#'   run_colab()
#' }
run_colab <- function(port = NULL, launch.browser = TRUE) {
  app_dir <- system.file("colab", package = "Comenta")

  if (app_dir == "") {
    stop("No s'ha trobat l'aplicaci\u{00f3}. Assegura't que el paquet est\u{00e0} instal\u{00b7}lat correctament.")
  }

  message("\U{1f680} Llan\u{00e7}ant Comenta: Anotaci\u{00f3} Col\u{00b7}laborativa")
  message("\U{1f4c2} Directori:", app_dir)

  shiny::runApp(
    appDir = app_dir,
    port = port,
    launch.browser = launch.browser
  )
}

#' Executar aplicació d'anotació de PDFs
#'
#' Llança l'aplicació Shiny per anotar PDFs amb PyMuPDF i IA.
#' Requereix Python 3 amb PyMuPDF instal·lat.
#'
#' @param port Port on executar l'aplicació (per defecte aleatori)
#' @param launch.browser Si obrir automàticament el navegador (TRUE per defecte)
#'
#' @export
#' @examples
#' \dontrun{
#'   run_pdf()
#' }
run_pdf <- function(port = NULL, launch.browser = TRUE) {
  app_dir <- system.file("pdf", package = "Comenta")

  if (app_dir == "") {
    stop("No s'ha trobat l'aplicaci\u{00f3}. Assegura't que el paquet est\u{00e0} instal\u{00b7}lat correctament.")
  }

  # Verificar Python i PyMuPDF
  python_ok <- tryCatch({
    reticulate::py_module_available("fitz") || reticulate::py_module_available("pymupdf")
  }, error = function(e) FALSE)

  if (!python_ok) {
    warning(
      "\u{26a0}\u{fe0f} PyMuPDF no detectat. Instal\u{00b7}la'l amb:\n",
      "   pip3 install PyMuPDF\n",
      "L'aplicaci\u{00f3} pot no funcionar correctament sense PyMuPDF."
    )
  }

  message("\U{1f680} Llan\u{00e7}ant Comenta: Anotaci\u{00f3} de PDFs")
  message("\U{1f4c2} Directori:", app_dir)

  # Copiar script Python (necessari per PyMuPDF)
  python_dir <- system.file("python", package = "Comenta")
  if (file.exists(file.path(python_dir, "anotar_pdf.py"))) {
    file.copy(
      file.path(python_dir, "anotar_pdf.py"),
      file.path(app_dir, "anotar_pdf.py"),
      overwrite = TRUE
    )
  }

  shiny::runApp(
    appDir = app_dir,
    port = port,
    launch.browser = launch.browser
  )
}

#' Executar aplicació d'anotació de gràfics
#'
#' Llança l'aplicació Shiny per anotar gràfics i imatges PNG.
#'
#' @param port Port on executar l'aplicació (per defecte aleatori)
#' @param launch.browser Si obrir automàticament el navegador (TRUE per defecte)
#'
#' @export
#' @examples
#' \dontrun{
#'   run_grafics()
#' }
run_grafics <- function(port = NULL, launch.browser = TRUE) {
  app_dir <- system.file("grafics", package = "Comenta")

  if (app_dir == "") {
    stop("No s'ha trobat l'aplicaci\u{00f3}. Assegura't que el paquet est\u{00e0} instal\u{00b7}lat correctament.")
  }

  message("\U{1f680} Llan\u{00e7}ant Comenta: Anotaci\u{00f3} de Gr\u{00e0}fics")
  message("\U{1f4c2} Directori:", app_dir)

  shiny::runApp(
    appDir = app_dir,
    port = port,
    launch.browser = launch.browser
  )
}

#' Executar aplicació d'anotació d'HTMLs
#'
#' Llança l'aplicació Shiny per anotar documents HTML amb
#' auto-interpretació per IA de taules, gràfics i seccions.
#'
#' @param port Port on executar l'aplicació (per defecte aleatori)
#' @param launch.browser Si obrir automàticament el navegador (TRUE per defecte)
#'
#' @export
#' @examples
#' \dontrun{
#'   run_public()
#' }
run_public <- function(port = NULL, launch.browser = TRUE) {
  app_dir <- system.file("public", package = "Comenta")

  if (app_dir == "") {
    stop("No s'ha trobat l'aplicaci\u{00f3}. Assegura't que el paquet est\u{00e0} instal\u{00b7}lat correctament.")
  }

  message("\U{1f680} Llan\u{00e7}ant Comenta: Anotaci\u{00f3} d'HTMLs P\u{00fa}blics")
  message("\U{1f4c2} Directori:", app_dir)

  shiny::runApp(
    appDir = app_dir,
    port = port,
    launch.browser = launch.browser
  )
}
