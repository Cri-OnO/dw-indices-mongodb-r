# Ejecutable de forma independiente a partir del CSV de peticiones.
library(ggplot2)
pet <- read.csv("resultados/peticiones.csv")
metodos <- c("COLLSCAN", "IXSCAN", "TEXTSEARCH")
pet$metodo <- factor(pet$metodo, levels = metodos)
stopifnot(nrow(pet) == 450, all(table(pet$ronda, pet$metodo) == 50), all(pet$latencia_ms > 0))
res <- do.call(rbind, lapply(split(pet, pet$metodo), function(g) {
  data.frame(metodo = g$metodo[1], peticiones = nrow(g), mediana_ms = median(g$latencia_ms),
             p95_ms = unname(quantile(g$latencia_ms, .95)), min_ms = min(g$latencia_ms), max_ms = max(g$latencia_ms))
}))
write.csv(res, "resultados/resumen.csv", row.names = FALSE)
solapes <- do.call(rbind, lapply(split(pet, list(pet$metodo, pet$ronda)), function(g) {
  pico <- max(vapply(g$inicio, function(t) sum(g$inicio <= t & g$fin > t), integer(1)))
  data.frame(ronda = g$ronda[1], metodo = g$metodo[1], pico_en_vuelo = pico,
             dispersion_inicio_ms = 1000 * diff(range(g$inicio)))
}))
write.csv(solapes, "resultados/concurrencia.csv", row.names = FALSE)
colores <- c(COLLSCAN = "#984816", IXSCAN = "#185D82", TEXTSEARCH = "#32785D")
tema <- theme_minimal(base_size = 13) + theme(panel.grid.minor = element_blank(),
  panel.grid.major.x = element_blank(), legend.position = "none",
  plot.title = element_text(face = "bold"), plot.title.position = "plot")
distribucion <- ggplot(pet, aes(metodo, latencia_ms, fill = metodo)) +
  geom_boxplot(width = .48, outlier.shape = 1) + scale_y_log10() +
  scale_fill_manual(values = colores) + tema +
  labs(title = "Latencia de las peticiones individuales", x = NULL, y = "Milisegundos (escala logarítmica)")
ggsave("graficos/distribucion.png", distribucion, width = 7.5, height = 3.5, dpi = 180, bg = "white")
puntos <- rbind(data.frame(metodo = res$metodo, estadistico = "Mediana", ms = res$mediana_ms),
                data.frame(metodo = res$metodo, estadistico = "Percentil 95", ms = res$p95_ms))
g <- ggplot(puntos, aes(metodo, ms, color = metodo, shape = estadistico)) +
  geom_line(aes(group = metodo), linewidth = .8) + geom_point(size = 3.8) +
  scale_color_manual(values = colores, guide = "none") + scale_y_log10() +
  tema + theme(legend.position = "bottom") +
  labs(title = "Tiempo típico y percentil 95", x = NULL, y = "Milisegundos (escala logarítmica)", shape = NULL)
ggsave("graficos/mediana_p95.png", g, width = 7.5, height = 3.5, dpi = 180, bg = "white")
print(res)
if (interactive()) print(distribucion)
