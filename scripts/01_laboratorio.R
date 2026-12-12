# Ejecutar desde la raíz del proyecto con source("scripts/01_laboratorio.R").
# Cada ejecución usa una colección nueva. Solo requiere un servidor local.
ejecutar_laboratorio <- function() {
  library(mongolite)
  library(jsonlite)
  uri <- Sys.getenv("MONGO_LAB_URI", "mongodb://127.0.0.1:27163")
  stopifnot(grepl("^mongodb://(127[.]0[.]0[.]1|localhost):[0-9]+/?$", uri))
  base <- "lab_indices_uti"
  coleccion <- paste0("articulos_", format(Sys.time(), "%Y%m%d_%H%M%S"), "_", Sys.getpid())
  con <- mongo(coleccion, base, uri)
  stopifnot(con$count() == 0)
  n <- 500100L
  categorias <- c("Ciencia de Datos", "Bases de Datos", "Inteligencia Artificial", "Big Data")
  titulos <- c("Aprendizaje profundo en biología", "Bases de datos y modelos NoSQL",
               "Redes neuronales en medicina", "Lenguaje natural con R", "Sistemas distribuidos")
  destacados <- c("Archivo", "Archivos científicos de la biblioteca", "Archivo y archivos de investigación")
  set.seed(123)
  for (primero in seq(1L, n, by = 10000L)) {
    id <- primero:min(primero + 9999L, n)
    especial <- id %% 500L == 0L
    cat_doc <- sample(categorias, length(id), replace = TRUE)
    titulo <- sample(titulos, length(id), replace = TRUE)
    cat_doc[especial] <- "Preservación digital"
    titulo[especial] <- destacados[1L + (id[especial] %/% 500L) %% 3L]
    # Fechas BSON con segundos únicos. Permiten verificar también el orden de los empates.
    fecha <- as.POSIXct("2020-01-01", tz = "UTC") + id * 360
    con$insert(data.frame(id_articulo = id, categoria = cat_doc, titulo = titulo,
                          visitas = sample(100:50000, length(id), replace = TRUE),
                          fecha_publicacion = fecha))
  }
  stopifnot(con$count() == n)
  dir.create("resultados/planes", recursive = TRUE, showWarnings = FALSE)
  dir.create("graficos", showWarnings = FALSE)
  json <- function(x) toJSON(x, auto_unbox = TRUE, digits = NA, null = "null")
  guardar <- function(x, nombre) writeLines(prettify(json(x)), paste0("resultados/planes/", nombre, ".json"), useBytes = TRUE)
  consulta <- function(filtro, proyeccion, orden = NULL, pista = NULL, limite = 25L) {
    cmd <- list(find = coleccion, filter = filtro, projection = proyeccion, limit = limite, singleBatch = TRUE)
    if (!is.null(orden)) cmd$sort <- orden
    if (!is.null(pista)) cmd$hint <- pista
    cmd
  }
  pedir <- function(cmd) con$run(json(cmd), simplify = FALSE)
  # mongolite 4.1.0 expone el comando del servidor explain mediante $run().
  auditar <- function(cmd, nombre) {
    p <- pedir(list(explain = cmd, verbosity = "executionStats"))
    # Conservar estadísticas y plan ganador sin rutas del servidor ni identidad del equipo.
    guardar(list(consulta = cmd, winningPlan = p$queryPlanner$winningPlan,
                 executionStats = p$executionStats), nombre)
    recorrer <- function(x) {
      if (!is.list(x)) return(character())
      c(x[["stage"]], unlist(lapply(x, recorrer), use.names = FALSE))
    }
    # queryPlan aparece en planes SBE. Los planes clásicos exponen directamente stage.
    plan <- p$queryPlanner$winningPlan
    if (!is.null(plan$queryPlan)) plan <- plan$queryPlan
    etapas <- unique(recorrer(plan))
    e <- p$executionStats
    data.frame(caso = nombre, etapas = paste(etapas, collapse = " > "), devueltos = e$nReturned,
               documentos = e$totalDocsExamined, claves = e$totalKeysExamined, servidor_ms = e$executionTimeMillis)
  }
  proy <- list("_id" = 0L, id_articulo = 1L, titulo = 1L)
  por_fecha <- list(fecha_publicacion = -1L)
  por_categoria <- list(categoria = "Preservación digital")
  vacio <- structure(list(), names = character())
  visitas <- consulta(list(visitas = list("$gt" = 45000L)), proy, limite = n)
  planes <- auditar(visitas, "visitas_antes")
  indice <- function(clave, nombre, ...) {
    spec <- c(list(key = clave, name = nombre), list(...))
    pedir(list(createIndexes = coleccion, indexes = list(spec)))
  }
  indice(list(visitas = 1L), "visitas_asc")
  planes <- rbind(planes, auditar(visitas, "visitas_despues"))
  indice(list(categoria = 1L, fecha_publicacion = -1L), "categoria_fecha")
  indice(list(titulo = "text"), "texto_es", default_language = "spanish")
  texto <- function(termino) list("$text" = list("$search" = termino, "$language" = "spanish"))
  score <- list("$meta" = "textScore")
  texto_cmd <- function(termino) consulta(texto(termino), c(proy, list(score = score)), list(score = score, id_articulo = 1L))
  comandos <- list(COLLSCAN = consulta(por_categoria, proy, por_fecha, list("$natural" = 1L)),
                   IXSCAN = consulta(por_categoria, proy, por_fecha),
                   TEXTSEARCH = texto_cmd("archivos"))
  for (nombre in names(comandos)) planes <- rbind(planes, auditar(comandos[[nombre]], nombre))
  planes <- rbind(planes, auditar(consulta(vacio, proy, por_fecha), "fecha_global"),
                  auditar(consulta(vacio, proy, por_fecha, "categoria_fecha"), "fecha_global_forzada"))
  write.csv(planes, "resultados/planes.csv", row.names = FALSE, fileEncoding = "UTF-8")
  print(planes)
  ids <- function(cmd) vapply(pedir(cmd)$cursor$firstBatch, function(r) as.integer(r$id_articulo), integer(1))
  stopifnot(identical(ids(comandos$COLLSCAN), ids(comandos$IXSCAN)))
  # Recoger TODOS los resultados lingüísticos, en lotes cuando sea necesario.
  recuperar <- function(termino) {
    con$find(json(texto(termino)), fields = json(c(proy, list(score = score))),
             sort = json(list(score = score, id_articulo = 1L)))
  }
  singular <- recuperar("archivo")
  plural <- recuperar("archivos")
  con_articulo <- recuperar("los archivos")
  solo_articulo <- con$count(json(texto("los")))
  stopifnot(nrow(plural) == con$count(json(por_categoria)),
            identical(sort(plural$id_articulo), seq(500L, n, by = 500L)),
            identical(singular, plural), identical(plural, con_articulo), solo_articulo == 0)
  relevancia <- unique(plural[c("titulo", "score")])
  write.csv(relevancia, "resultados/relevancia.csv", row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(data.frame(consulta = c("archivo", "archivos", "los archivos", "los"),
                       coincidencias = c(nrow(singular), nrow(plural), nrow(con_articulo), solo_articulo)),
            "resultados/idioma.csv", row.names = FALSE)
  meta <- list(documentos = n, coincidencias = nrow(plural), MongoDB = pedir(list(buildInfo=1L))$version,
               R = as.character(getRversion()), mongolite = as.character(packageVersion("mongolite")),
               ggplot2 = as.character(packageVersion("ggplot2")), fecha = as.character(Sys.Date()),
               rstudio = Sys.getenv("RSTUDIO") == "1", motor = "WiredTiger")
  writeLines(prettify(json(meta)), "resultados/entorno.json")
  source("scripts/02_concurrencia.R", local = TRUE, encoding = "UTF-8")
  medir(comandos = lapply(comandos, json), uri = uri, base = base, coleccion = coleccion)
  source("scripts/03_graficos.R", local = TRUE, encoding = "UTF-8")
  source("scripts/04_visitas.R", local = TRUE, encoding = "UTF-8")
  medir_visitas(con, coleccion)
}
ejecutar_laboratorio()
