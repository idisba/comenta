#' Registre d'ús anònim de l'app
#'
#' Desa un esdeveniment per línia en CSV mensuals (us_AAAA-MM.csv).
#' NO es desen IP, noms d'usuari ni contingut. De la IP només se'n deriva:
#'  - pais i regio: amb una base de dades GeoIP local (no s'envia a tercers)
#'  - visitant: hash de IP + navegador amb una clau secreta que canvia cada dia
#'    (compta visitants únics per dia, també dins d'una mateixa xarxa, però no
#'    permet identificar ni seguir ningú entre dies)
#'
#' Configuració (variables d'entorn):
#'  - COMENTA_LOG_DIR: directori (per defecte /var/log/shiny-server/comenta)
#'  - COMENTA_GEOIP_DB: taula GeoIP preparada amb preparar_geoip() (per defecte
#'    /usr/local/share/GeoIP/comenta_geoip.rds). Font: DB-IP Lite (CC BY 4.0).
#'  - COMENTA_LOG_MESOS: mesos de conservació (per defecte 24)

# Directori del registre
dir_registre <- function() {
  Sys.getenv("COMENTA_LOG_DIR", "/var/log/shiny-server/comenta")
}

# ---- IP: ubicació i visitant pseudònim (la IP mai es desa) ----

#' IP del client a partir de la petició de Shiny
#'
#' Darrere d'Apache la IP real ve a X-Forwarded-For (la primera de la llista).
#'
#' @param request session$request
#' @return IP en text o "" si no es troba
ip_client <- function(request) {
  xff <- request$HTTP_X_FORWARDED_FOR %||% ""
  ip <- if (nzchar(xff)) trimws(strsplit(xff, ",")[[1]][1]) else request$REMOTE_ADDR %||% ""
  if (is.na(ip)) "" else ip
}

# IPv4 a número (NA si no és IPv4)
ip_a_numero <- function(ip) {
  parts <- suppressWarnings(as.numeric(strsplit(ip, ".", fixed = TRUE)[[1]]))
  if (length(parts) != 4 || anyNA(parts) || any(parts < 0 | parts > 255)) return(NA_real_)
  sum(parts * 256^(3:0))
}

#' Comprovar si una IP pertany a algun rang CIDR
#'
#' @param ip IPv4
#' @param rangs Vector de rangs CIDR ("10.0.0.0/8")
#' @return TRUE/FALSE
ip_en_rangs <- function(ip, rangs) {
  n <- ip_a_numero(ip)
  if (is.na(n)) return(FALSE)
  for (rang in rangs) {
    trossos <- strsplit(trimws(rang), "/", fixed = TRUE)[[1]]
    base <- ip_a_numero(trossos[1])
    bits <- if (length(trossos) == 2) as.numeric(trossos[2]) else 32
    if (is.na(base) || is.na(bits)) next
    mida <- 2^(32 - bits)
    if (floor(n / mida) == floor(base / mida)) return(TRUE)
  }
  FALSE
}

# Ruta de la taula GeoIP preparada
fitxer_geoip <- function() {
  Sys.getenv("COMENTA_GEOIP_DB", "/usr/local/share/GeoIP/comenta_geoip.rds")
}

# IPv4 (vector) a número
ipv4_a_numero <- function(ips) {
  m <- matrix(suppressWarnings(as.numeric(unlist(strsplit(ips, ".", fixed = TRUE)))),
              ncol = 4, byrow = TRUE)
  as.vector(m %*% 256^(3:0))
}

#' Preparar la taula GeoIP a partir del CSV de DB-IP City Lite
#'
#' Es fa una vegada al mes (la base de dades s'actualitza mensualment).
#' Es queda només amb IPv4, país i regió, i fusiona rangs consecutius iguals:
#' el resultat ocupa pocs MB i la cerca és instantània.
#' Font: https://db-ip.com/db/download/ip-to-city-lite (CC BY 4.0, atribució a DB-IP.com)
#'
#' @param csv Fitxer dbip-city-lite-AAAA-MM.csv.gz
#' @param desti Fitxer .rds de sortida
#' @return Nombre de rangs desats (invisible)
preparar_geoip <- function(csv, desti = fitxer_geoip()) {
  message("Llegint ", csv, " ...")
  cols <- c("inici", "final", "continent", "pais", "regio", "ciutat", "lat", "lon")
  d <- if (requireNamespace("data.table", quietly = TRUE)) {
    data.table::fread(csv, header = FALSE, select = c(1, 4, 5),
                      col.names = c("inici", "pais", "regio"),
                      encoding = "UTF-8", data.table = FALSE)
  } else {
    utils::read.csv(csv, header = FALSE, col.names = cols, encoding = "UTF-8",
                    stringsAsFactors = FALSE)[, c("inici", "pais", "regio")]
  }
  # Només IPv4
  d <- d[!grepl(":", d$inici, fixed = TRUE), c("inici", "pais", "regio")]
  d$inici <- ipv4_a_numero(d$inici)
  d <- d[order(d$inici), ]
  d$regio[is.na(d$regio)] <- ""
  # Fusionar rangs consecutius amb el mateix país i regió
  clau <- paste(d$pais, d$regio, sep = "|")
  canvi <- c(TRUE, clau[-1] != clau[-length(clau)])
  geo <- list(
    inici = d$inici[canvi],
    pais  = d$pais[canvi],
    regio = d$regio[canvi],
    font  = basename(csv),
    data  = Sys.Date()
  )
  dir.create(dirname(desti), recursive = TRUE, showWarnings = FALSE)
  saveRDS(geo, desti)
  message("Desats ", length(geo$inici), " rangs a ", desti)
  invisible(length(geo$inici))
}

# Taula GeoIP en memòria (es carrega una vegada per procés)
.cache_geoip <- new.env(parent = emptyenv())

carregar_geoip <- function() {
  db <- fitxer_geoip()
  if (!file.exists(db)) return(NULL)
  modif <- file.mtime(db)
  if (is.null(.cache_geoip$geo) || !identical(.cache_geoip$modif, modif)) {
    .cache_geoip$geo <- readRDS(db)
    .cache_geoip$modif <- modif
  }
  .cache_geoip$geo
}

#' Ubicació aproximada (país i regió) d'una IP amb la taula GeoIP local
#'
#' La IP no surt del servidor. Sense taula GeoIP o amb IPv6 retorna
#' "desconegut"; IP privades (xarxa interna/AWS) retornen "local".
#'
#' @param ip IP del client
#' @return list(pais, regio)
ubicacio_ip <- function(ip) {
  desconegut <- list(pais = "desconegut", regio = "")
  if (!nzchar(ip %||% "")) return(desconegut)
  privades <- c("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8")
  if (ip_en_rangs(ip, privades) || ip == "::1") return(list(pais = "local", regio = ""))

  n <- ip_a_numero(ip)
  geo <- carregar_geoip()
  if (is.na(n) || is.null(geo)) return(desconegut)
  i <- findInterval(n, geo$inici)
  if (i == 0 || geo$pais[i] %in% c("", "ZZ")) return(desconegut)
  list(pais = geo$pais[i], regio = geo$regio[i])
}

# Clau secreta del dia (fitxer al directori del registre; canvia cada dia)
clau_del_dia <- function(dir) {
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  fitxer <- file.path(dir, ".clau_dia")
  avui <- format(Sys.Date())
  if (file.exists(fitxer)) {
    linia <- readLines(fitxer, n = 1, warn = FALSE)
    if (length(linia) == 1 && startsWith(linia, paste0(avui, ":"))) {
      return(sub("^[^:]*:", "", linia))
    }
  }
  # Clau nova: la d'ahir es perd i els hash d'ahir ja no es poden relacionar
  clau <- paste(sample(c(letters, LETTERS, 0:9), 32, replace = TRUE), collapse = "")
  writeLines(paste0(avui, ":", clau), fitxer)
  Sys.chmod(fitxer, "0600")
  clau
}

#' Identificador pseudònim del visitant (vàlid només per a avui)
#'
#' Combina IP i navegador (User-Agent): així es distingeixen persones que
#' surten per la mateixa IP pública (p. ex. tota la xarxa d'IDISBA).
#'
#' @param ip IP del client
#' @param user_agent Capçalera User-Agent
#' @param dir Directori del registre (on es desa la clau del dia)
#' @return 10 caràcters hexadecimals
visitant_del_dia <- function(ip, user_agent = "", dir = dir_registre()) {
  if (!nzchar(ip)) return("")
  substr(rlang::hash(paste0(clau_del_dia(dir), "|", ip, "|", user_agent %||% "")), 1, 10)
}

#' Tipus de dispositiu a partir del User-Agent
#'
#' @param user_agent Capçalera User-Agent
#' @return "mobil", "tauleta", "ordinador" o "desconegut"
tipus_dispositiu <- function(user_agent) {
  ua <- user_agent %||% ""
  if (!nzchar(ua)) return("desconegut")
  if (grepl("iPad|Tablet", ua)) return("tauleta")
  if (grepl("Mobi|Android|iPhone", ua)) return("mobil")
  "ordinador"
}

# ---- Escriptura ----

# Esborrar fitxers més antics que COMENTA_LOG_MESOS
netejar_registres_antics <- function(dir) {
  mesos <- suppressWarnings(as.integer(Sys.getenv("COMENTA_LOG_MESOS", "24")))
  if (is.na(mesos) || mesos < 1) return(invisible())
  # Inclou els fitxers apartats per canvi de format (us_AAAA-MM_v....csv)
  fitxers <- list.files(dir, pattern = "^us_\\d{4}-\\d{2}(_v\\d+)?\\.csv$", full.names = TRUE)
  if (length(fitxers) == 0) return(invisible())
  mes_fitxer <- as.Date(paste0(substr(basename(fitxers), 4, 10), "-01"))
  limit <- seq(as.Date(format(Sys.Date(), "%Y-%m-01")), by = paste0("-", mesos, " months"), length.out = 2)[2]
  unlink(fitxers[mes_fitxer < limit])
}

#' Registrar un esdeveniment d'ús
#'
#' Mai atura l'app: si no es pot escriure (p. ex. executant des de
#' RStudio sense permisos), simplement no es registra.
#'
#' @param sessio Identificador curt de sessió
#' @param esdeveniment inici, fi, document, ia, error_ia, anotacio, descarrega
#' @param detall Informació tècnica (tipus de document, model IA, durada...)
#' @param visitant Hash diari del visitant (només a l'inici)
#' @param pais Codi ISO del país (només a l'inici)
#' @param regio Regió (només a l'inici)
#' @param dispositiu ordinador / mobil / tauleta (només a l'inici)
#' @param app Nom de l'app
#' @return invisible(TRUE) si s'ha escrit
registrar_us <- function(sessio, esdeveniment, detall = "", visitant = "",
                         pais = "", regio = "", dispositiu = "", app = "public") {
  tryCatch(suppressWarnings({
    dir <- dir_registre()
    if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
    # Sense permisos d'escriptura (p. ex. des de RStudio): no registrar
    if (!dir.exists(dir) || file.access(dir, 2) != 0) return(invisible(FALSE))
    if (esdeveniment == "inici") netejar_registres_antics(dir)

    fitxer <- file.path(dir, paste0("us_", format(Sys.Date(), "%Y-%m"), ".csv"))
    fila <- data.frame(
      data_hora    = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
      app          = app,
      sessio       = sessio,
      esdeveniment = esdeveniment,
      detall       = substr(gsub("[\r\n]+", " ", as.character(detall)), 1, 150),
      visitant     = visitant,
      pais         = pais,
      regio        = regio,
      dispositiu   = dispositiu,
      stringsAsFactors = FALSE
    )
    # Si el fitxer és d'una versió amb altres columnes, s'aparta i se'n comença un de nou
    if (file.exists(fitxer)) {
      capcalera <- readLines(fitxer, n = 1, warn = FALSE)
      esperada <- paste0('"', names(fila), '"', collapse = ",")
      if (!identical(capcalera, esperada)) {
        file.rename(fitxer, sub("\\.csv$", paste0("_v", format(Sys.time(), "%Y%m%d%H%M%S"), ".csv"), fitxer))
      }
    }
    nou <- !file.exists(fitxer)
    utils::write.table(fila, fitxer, sep = ",", append = !nou, col.names = nou,
                       row.names = FALSE, qmethod = "double", fileEncoding = "UTF-8")
    invisible(TRUE)
  }), error = function(e) invisible(FALSE))
}

#' Informació d'ús derivada d'una petició HTTP (sense desar la IP)
#'
#' @param req Petició (entorn Rook): la de la pàgina (ui) o session$request
#' @return list(visitant, pais, regio, dispositiu)
info_peticio <- function(req) {
  ip <- tryCatch(ip_client(req), error = function(e) "")
  ua <- tryCatch(req$HTTP_USER_AGENT %||% "", error = function(e) "")
  lloc <- tryCatch(ubicacio_ip(ip), error = function(e) list(pais = "desconegut", regio = ""))
  list(
    visitant   = tryCatch(visitant_del_dia(ip, ua), error = function(e) ""),
    pais       = lloc$pais,
    regio      = lloc$regio,
    dispositiu = tipus_dispositiu(ua)
  )
}

#' Script per a la UI que passa la informació d'ús a la sessió
#'
#' Shiny Server no passa les capçaleres HTTP (IP real via Apache, navegador)
#' a la sessió websocket, però sí a la petició inicial de la pàgina. Per això
#' la UI ha de ser una funció: ui <- function(req) tagList(pagina, script_registre(req)).
#' Al navegador només hi arriben dades derivades (país, regió, dispositiu i el
#' hash diari), mai la IP.
#'
#' @param req Petició de la pàgina
#' @param input_id Id de l'input de Shiny que rebrà la informació
#' @return tag script
script_registre <- function(req, input_id = "registre_info") {
  info <- tryCatch(info_peticio(req), error = function(e) list())
  json <- gsub("<", "\\u003c", as.character(jsonlite::toJSON(info, auto_unbox = TRUE)))
  shiny::tags$script(shiny::HTML(sprintf(
    "$(document).on('shiny:connected', function() { Shiny.setInputValue('%s', %s); });",
    input_id, json
  )))
}

#' Registrar l'inici d'una sessió de Shiny
#'
#' @param session Sessió de Shiny
#' @param info Informació de script_registre() (input$registre_info). Si és
#'   NULL es dedueix de session$request (no funciona darrere de Shiny Server).
#' @param app Nom de l'app
#' @return Identificador curt de sessió
registrar_inici_sessio <- function(session, info = NULL, app = "public") {
  id <- substr(session$token, 1, 8)
  if (is.null(info)) info <- info_peticio(session$request)
  # Valors arribats del navegador: només text curt
  camp <- function(x) substr(as.character(info[[x]] %||% "")[1], 1, 60)
  registrar_us(id, "inici", visitant = camp("visitant"), pais = camp("pais"),
               regio = camp("regio"), dispositiu = camp("dispositiu"), app = app)
  id
}

# ---- Lectura i resum ----

#' Llegir tot el registre d'ús
#'
#' Al fitxer, visitant/país/regió/dispositiu només són a la línia "inici" de
#' cada sessió. Aquí s'omplen a totes les files de la mateixa sessió perquè
#' es puguin filtrar i agrupar directament (p. ex. consultes IA per regió).
#'
#' @param dir Directori del registre
#' @return data.frame amb tots els esdeveniments
llegir_registre_us <- function(dir = dir_registre()) {
  fitxers <- list.files(dir, pattern = "^us_.*\\.csv$", full.names = TRUE)
  if (length(fitxers) == 0) {
    stop("No hi ha registres a ", dir)
  }
  cols <- c("data_hora", "app", "sessio", "esdeveniment", "detall",
            "visitant", "pais", "regio", "dispositiu")
  # Lectura per posició: les columnes noves sempre s'afegeixen al final, així
  # es poden llegir fitxers antics (menys columnes) i fitxers barrejats
  dades <- do.call(rbind, lapply(fitxers, function(f) {
    d <- utils::read.csv(f, header = FALSE, skip = 1, col.names = cols, fill = TRUE,
                         stringsAsFactors = FALSE, fileEncoding = "UTF-8",
                         colClasses = "character")
    d[is.na(d)] <- ""
    d
  }))
  dades$data_hora <- as.POSIXct(dades$data_hora)
  dades$dia <- as.Date(dades$data_hora)

  # Omplir les dades de sessió a partir de la seva línia "inici"
  inicis <- dades[dades$esdeveniment == "inici", ]
  pos <- match(dades$sessio, inicis$sessio)
  for (c in c("visitant", "pais", "regio", "dispositiu")) {
    buit <- !nzchar(dades[[c]]) & !is.na(pos)
    dades[[c]][buit] <- inicis[[c]][pos[buit]]
  }
  dades
}

#' Resum d'ús de l'app
#'
#' @param dir Directori del registre
#' @param des_de Data inicial (Date o "AAAA-MM-DD"), opcional
#' @return Llista amb resum general, ús per dia, països, regions, consultes IA
#'   per regió, dispositius, accions i models IA, i errors IA
resum_us <- function(dir = dir_registre(), des_de = NULL) {
  d <- llegir_registre_us(dir)
  if (!is.null(des_de)) d <- d[d$dia >= as.Date(des_de), ]

  sessions <- d[d$esdeveniment == "inici", ]
  fins <- d[d$esdeveniment == "fi", ]
  ia <- d[d$esdeveniment == "ia", ]
  errors <- d[d$esdeveniment == "error_ia", ]

  # Visitants únics: el hash només és vàlid dins del mateix dia
  amb_visitant <- sessions[nzchar(sessions$visitant), ]
  visitants_dia <- unique(amb_visitant[, c("dia", "visitant")])

  # Etiqueta "país / regió"
  etiqueta_regio <- function(x) {
    ifelse(!nzchar(x$pais), "(sessi\u{00f3} sense inici)",
           ifelse(nzchar(x$regio), paste0(x$pais, " / ", x$regio), x$pais))
  }

  taula <- function(x, nom, valor) {
    if (length(x) == 0) return(data.frame())
    t <- as.data.frame(table(x), stringsAsFactors = FALSE)
    names(t) <- c(nom, valor)
    t <- t[order(-t[[valor]]), , drop = FALSE]
    rownames(t) <- NULL
    t
  }

  general <- data.frame(
    sessions              = nrow(sessions),
    visitants_dia_suma    = nrow(visitants_dia),
    dies_amb_us           = length(unique(sessions$dia)),
    durada_mitjana_min    = round(mean(suppressWarnings(as.numeric(fins$detall)), na.rm = TRUE), 1),
    documents_pujats      = sum(d$esdeveniment == "document"),
    consultes_ia          = nrow(ia),
    errors_ia             = nrow(errors),
    anotacions            = sum(d$esdeveniment == "anotacio"),
    descarregues          = sum(d$esdeveniment == "descarrega")
  )

  # Sessions i visitants únics per dia
  per_dia <- if (nrow(sessions) == 0) data.frame() else {
    dies <- sort(unique(sessions$dia))
    data.frame(
      dia       = dies,
      sessions  = vapply(dies, function(x) sum(sessions$dia == x), integer(1)),
      visitants = vapply(dies, function(x) sum(visitants_dia$dia == x), integer(1))
    )
  }

  list(
    general          = general,
    per_dia          = per_dia,
    paisos           = taula(sessions$pais, "pais", "sessions"),
    regions          = taula(etiqueta_regio(sessions), "regio", "sessions"),
    ia_per_regio     = taula(etiqueta_regio(ia), "regio", "consultes"),
    dispositius      = taula(sessions$dispositiu, "dispositiu", "sessions"),
    # Files antigues sense tipus d'acció ("proveidor:model")
    accions_ia       = taula(ifelse(grepl(" | ", ia$detall, fixed = TRUE),
                                    sub(" \\|.*$", "", ia$detall), "(sense dada)"),
                             "accio", "consultes"),
    models_ia        = taula(sub("^.*\\| ", "", ia$detall), "model", "consultes"),
    errors_ia        = taula(errors$detall, "error", "vegades")
  )
}
