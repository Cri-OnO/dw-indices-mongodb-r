# Comparación dirigida adicional. El rango visitas > 45000 ya se audita en
# 01_laboratorio.R. Aquí se mide la igualdad exacta de la guía con dos planes.
medir_visitas <- function(con, coleccion) {
  planes <- c(COLLSCAN = '{"$natural":1}', IXSCAN = '"visitas_asc"')
  ejecutar <- function(pista) {
    cmd <- sprintf('{"find":"%s","filter":{"visitas":49990},"projection":{"_id":0,"id_articulo":1},"hint":%s,"singleBatch":true}', coleccion, pista)
    inicio <- as.numeric(Sys.time())
    filas <- con$run(cmd, simplify = FALSE)$cursor$firstBatch
    list(ids = sort(vapply(filas, function(f) as.integer(f$id_articulo), integer(1))),
         ms = 1000 * (as.numeric(Sys.time()) - inicio))
  }
  invisible(lapply(planes, ejecutar))
  registros <- list()
  for (i in 1:20) {
    metodos <- if (i %% 2) names(planes) else rev(names(planes))
    par <- lapply(planes[metodos], ejecutar)
    stopifnot(identical(par$COLLSCAN$ids, par$IXSCAN$ids))
    for (metodo in metodos) {
      x <- par[[metodo]]
      registros[[length(registros) + 1]] <- data.frame(repeticion=i, metodo=metodo, filas=length(x$ids), ms=x$ms)
    }
  }
  write.csv(do.call(rbind, registros), "resultados/visitas_49990.csv", row.names = FALSE)
}
