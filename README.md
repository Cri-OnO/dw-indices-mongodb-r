# Índices B-Tree y de texto en MongoDB desde RStudio

Práctica de Ciencia de Datos de Cristopher Freire, Universidad Indoamérica. El experimento compara las consultas de una biblioteca digital sobre 500.100 publicaciones sintéticas. Para recuperar los 25 artículos más recientes de Preservación digital, el índice compuesto examinó 25 documentos. El escaneo completo examinó 500.100. [Leer el informe en PDF](informe/Informe_Indices_MongoDB.pdf)

| Carpeta | Contenido |
|---|---|
| [informe](informe/) | Informe técnico con enlace al repositorio, PDF, Word y versión Markdown. |
| [scripts](scripts/) | Generación del catálogo, índices y auditorías, prueba concurrente, gráficos y ejercicio dirigido. |
| [resultados](resultados/) | Peticiones individuales, percentiles, concurrencia observada, relevancia y siete planes de ejecución en JSON. |
| [graficos](graficos/) | Gráficos de ggplot2 y evidencia de la sesión en RStudio. |

## Reproducir en RStudio

1. Iniciar MongoDB Community con una carpeta de datos de laboratorio. Ejemplo con una carpeta existente: `mongod --dbpath "C:/datos/laboratorio" --bind_ip 127.0.0.1 --port 27163`.
2. Abrir `IndicesMongoDB.Rproj`. En la consola ejecutar `install.packages(c("mongolite","jsonlite","ggplot2"))` si faltan dependencias. El paquete `parallel` se incluye con R.
3. Ejecutar `source("scripts/01_laboratorio.R", encoding="UTF-8")`. El script crea una colección nueva en `lab_indices_uti` y escribe los resultados de la ejecución en las carpetas del proyecto. Si MongoDB está en el puerto local estándar, configurar antes `Sys.setenv(MONGO_LAB_URI="mongodb://127.0.0.1:27017")`.
4. Para regenerar únicamente las figuras a partir de las mediciones publicadas, ejecutar `source("scripts/03_graficos.R", encoding="UTF-8")`.

## Leer los resultados

En cada método se coordinaron 50 clientes con conexiones independientes en tres rondas. `resultados/peticiones.csv` conserva una fila por petición con las marcas de tiempo del cliente en segundos Unix y la latencia en milisegundos. `resultados/concurrencia.csv` indica cuántas peticiones llegaron a estar simultáneamente en curso por ronda. Las comparaciones entre equipos dependen de la caché y de la planificación del sistema operativo.

Los dos planes de metadatos devuelven los mismos 25 identificadores en el mismo orden. La búsqueda por texto ordena por relevancia dentro de la misma población de 1.000 candidatos. En los planes JSON, MongoDB denomina esta etapa `TEXT_MATCH`. El informe emplea `TEXTSEARCH` como nombre del escenario.
