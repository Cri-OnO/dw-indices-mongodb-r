# Un cliente y una conexión persistente por trabajador. Todas las peticiones
# apuntan a la colección local de laboratorio. Se omiten conexión y calentamiento.
medir <- function(comandos, uri, base, coleccion) {
  clientes <- 50L
  cl <- parallel::makePSOCKcluster(clientes, rscript = file.path(R.home("bin"), "Rscript"),
                                   rscript_args = "--vanilla")
  on.exit(parallel::stopCluster(cl), add = TRUE)
  parallel::clusterExport(cl, c("comandos", "uri", "base", "coleccion"), envir = environment())
  invisible(parallel::clusterEvalQ(cl, {
    cliente <- mongolite::mongo(coleccion, base, uri)
    cliente$run('{"ping":1}')
    Sys.getpid()
  }))
  local_con <- mongolite::mongo(coleccion, base, uri)
  for (cmd in comandos) invisible(local_con$run(cmd, simplify = FALSE))
  consultar <- function(id, metodo, salida) {
    pausa <- salida - as.numeric(Sys.time())
    if (pausa > 0) Sys.sleep(pausa)
    inicio <- as.numeric(Sys.time())
    lote <- cliente$run(comandos[[metodo]], simplify = FALSE)$cursor$firstBatch
    fin <- as.numeric(Sys.time())
    stopifnot(length(lote) == 25L)
    data.frame(cliente = id, pid = Sys.getpid(), metodo = metodo, inicio = inicio,
               fin = fin, latencia_ms = 1000 * (fin - inicio), filas = length(lote))
  }
  # Entorno global del trabajador. No serializar la colección ni el clúster.
  environment(consultar) <- .GlobalEnv
  orden <- c("COLLSCAN", "IXSCAN", "TEXTSEARCH")
  lotes <- list()
  for (ronda in 1:3) {
    for (metodo in orden) {
      # Liberación común en el reloj del mismo equipo, tras distribuir el trabajo.
      salida <- as.numeric(Sys.time()) + 2
      respuestas <- parallel::clusterMap(cl, consultar, seq_len(clientes),
                  MoreArgs = list(metodo = metodo, salida = salida), SIMPLIFY = FALSE)
      lote <- do.call(rbind, respuestas)
      lote$ronda <- ronda
      lote$salida <- salida
      stopifnot(length(unique(lote$pid)) == clientes)
      lotes[[length(lotes) + 1L]] <- lote
      message("Ronda ", ronda, " · ", metodo, " · ", nrow(lote), " consultas")
    }
    orden <- c(orden[-1], orden[1])
  }
  datos <- do.call(rbind, lotes)
  anterior <- options(digits = 17)
  on.exit(options(anterior), add = TRUE)
  write.csv(datos, "resultados/peticiones.csv", row.names = FALSE)
}
