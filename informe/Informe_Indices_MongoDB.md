# Índices B-Tree e invertidos en MongoDB

Cristopher Freire · Universidad Indoamérica · Ciencia de Datos · 11 de diciembre de 2026

[Repositorio de la práctica](https://github.com/Cri-OnO/dw-indices-mongodb-r)

## 1. Consultas por categoría y fecha

En un catálogo de 500.100 publicaciones, localizar las 25 más recientes de una categoría exigió leer 500.100 documentos con un escaneo completo y solo 25 con el índice compuesto. Ambas consultas devolvieron los mismos identificadores en el mismo orden.

Se simuló la biblioteca digital de la universidad con semilla 123. Cada documento contiene un identificador, un título, una categoría, visitas y una fecha BSON. Se asignaron 1.000 artículos a Preservación digital, aproximadamente el 0,20 % del catálogo.

### Cómo funciona el árbol

El índice {categoria: 1, fecha_publicacion: -1} ordena primero por categoría. Dentro de cada categoría, las claves quedan ordenadas de la fecha más reciente a la más antigua. Al fijar la categoría por igualdad, MongoDB puede recorrer ese tramo del árbol y detenerse tras las primeras 25 claves. FETCH lee los títulos de los documentos.

| Consulta | Etapas decisivas | Claves | Documentos |
|---|---|---|---|
| Categoría, escaneo forzado | COLLSCAN + SORT | 0 | 500.100 |
| Categoría, plan elegido | IXSCAN sin SORT | 25 | 25 |
| Fecha global, plan elegido | COLLSCAN + SORT | 0 | 500.100 |
| Fecha global, índice forzado | IXSCAN + SORT | 500.100 | 25 |

Tabla 1. Contadores de executionStats. Cada consulta devuelve 25 publicaciones.

Sin fijar la categoría, cada tramo del árbol conserva su propio orden temporal. Para obtener un orden global el servidor agregó SORT, incluso al forzar el índice compuesto. Un catálogo que también necesite un listado global por fecha podría evaluar un índice independiente sobre fecha_publicacion.

## 2. Búsqueda de texto en español

Se creó un índice de texto en titulo con default_language = «spanish». El índice invertido asocia cada raíz con los documentos en los que aparece. MongoDB tokeniza los títulos, aplica stemming mediante reglas de sufijos y descarta palabras vacías del idioma. Así puede recuperar variantes de una palabra sin recorrer todos los títulos.

Para aislar el efecto del idioma, tres títulos de la categoría Preservación digital contienen «archivo», «archivos» o ambas formas. El resto del catálogo utiliza títulos de otros temas. Se compararon los identificadores y las puntuaciones de los resultados completos.

| Consulta | Coincidencias | Observación |
|---|---|---|
| archivo | 1.000 | Forma singular |
| archivos | 1.000 | Mismos artículos y puntuaciones |
| los archivos | 1.000 | Añadir el artículo conserva el resultado |
| los | 0 | Palabra vacía por sí sola |

### Relevancia de los tres títulos

| Título del documento | textScore |
|---|---|
| Archivo y archivos de investigación | 1,250 |
| Archivo | 1,000 |
| Archivos científicos de la biblioteca | 0,667 |

El título que contiene las dos variantes recibió la mayor puntuación. El título breve «Archivo» quedó segundo. La puntuación expresa relevancia relativa dentro de esta consulta. Para devolver los 25 primeros se ordenó por textScore descendente y, en caso de empate, por identificador ascendente.

El plan registrado incluyó TEXT_MATCH, TEXT_OR e IXSCAN, y examinó 1.000 claves y 1.000 documentos. La etiqueta TEXTSEARCH de los gráficos identifica esta carga. El SORT de este plan ordena por relevancia.

## 3. Prueba de 50 clientes concurrentes

Se ejecutó R 4.6.2 desde RStudio con mongolite 4.1.0 y MongoDB Community 8.0.16 (WiredTiger). Cincuenta procesos de R mantuvieron conexiones independientes al servidor local. Después de calentar las tres consultas, se fijó una hora común de salida para cada grupo. Se rotó el orden de los métodos entre tres rondas.

Cada método acumuló 150 peticiones y devolvió 25 documentos por petición. La latencia se midió en el cliente desde el envío hasta la recepción y conversión del primer lote. La preparación de conexiones quedó fuera del intervalo. Los tiempos de executionStats se conservan por separado en los planes JSON.

| Método | Peticiones | Mediana (ms) | P95 (ms) |
|---|---|---|---|
| COLLSCAN | 150 | 1.030,89 | 1.228,58 |
| IXSCAN | 150 | 0,97 | 17,49 |
| TEXTSEARCH | 150 | 13,45 | 28,30 |

Tabla 2. P95 señala el tiempo en el que terminó el 95 % de las peticiones de cada método.

![Figura 1. Distribución de las 150 latencias por método. El eje vertical es logarítmico.](../graficos/distribucion.png)

Figura 1. Distribución de las 150 latencias por método. El eje vertical es logarítmico.

Los 50 clientes recibieron la señal en cada ronda. Según los intervalos medidos en el cliente, los picos de peticiones en curso fueron 50/50/50 para COLLSCAN, 18/25/22 para IXSCAN y 44/47/38 para TEXTSEARCH. Las consultas breves pudieron finalizar mientras otros procesos aún se activaban.

## 4. Interpretación de la latencia

Para los dos métodos que resolvieron exactamente la misma búsqueda por metadatos, la mediana pasó de 1.030,89 a 0,97 ms. La reducción de lecturas observada en el plan explica por qué esta categoría selectiva se beneficia del índice.

![Figura 2. Mediana y percentil 95 por método. La distancia entre ambos muestra cuánto se alargaron las peticiones más lentas.](../graficos/mediana_p95.png)

Figura 2. Mediana y percentil 95 por método. La distancia entre ambos muestra cuánto se alargaron las peticiones más lentas.

TEXTSEARCH trabajó sobre los mismos 1.000 candidatos y seleccionó los 25 primeros por relevancia. Incluye cálculo de puntuaciones y otro criterio de orden. Su latencia describe el coste de ese servicio de búsqueda. Solo los dos métodos de metadatos permiten atribuir directamente la diferencia al índice compuesto.

![Figura 3. Tabla de las mediciones guardadas, abierta en el visor de datos de RStudio.](../graficos/rstudio.png)

Figura 3. Tabla de las mediciones guardadas, abierta en el visor de datos de RStudio.

Los datos son sintéticos y se midieron con cachés calentadas, en un equipo local y durante tres rondas. La distribución de categorías, el tamaño de los títulos y la carga de otros usuarios pueden cambiar el resultado en producción.

## 5. Ejercicio dirigido y reproducción

Para el filtro visitas > 45.000, ambos planes devolvieron 50.248 artículos. Antes de crear el índice, COLLSCAN examinó 500.100 documentos. Después, el índice ascendente sobre visitas examinó 50.248 claves y 50.248 documentos.

También se repitió 20 veces por plan la igualdad visitas = 49.990, alternando el orden y comprobando los identificadores. Cada consulta recuperó 7 artículos. Las medianas sin carga concurrente fueron 182,00 ms con COLLSCAN y 0,38 ms con IXSCAN.

### Código y evidencia

Con MongoDB activo en el puerto local 27163, abrir IndicesMongoDB.Rproj y ejecutar desde la consola de RStudio:

source("scripts/01_laboratorio.R", encoding = "UTF-8")

El script genera una colección independiente por ejecución. El comando explain con verbosity = «executionStats» se envía desde con$run(). Esta es la interfaz que expone mongolite 4.1.0. Los JSON guardados conservan la consulta, el plan ganador y las estadísticas.

[Abrir scripts documentados en R](https://github.com/Cri-OnO/dw-indices-mongodb-r/tree/main/scripts)

[Consultar mediciones CSV y planes de ejecución JSON](https://github.com/Cri-OnO/dw-indices-mongodb-r/tree/main/resultados)

### Fuentes

Universidad Indoamérica. Guía práctica de análisis avanzado de índices B-Tree e invertidos y cátedra temática MongoDB Indexing & R Integration. Material docente facilitado para la actividad.

[MongoDB Manual · Ordenación mediante índices](https://www.mongodb.com/docs/manual/tutorial/sort-results-with-indexes/)

[MongoDB Manual · Propiedades de los índices de texto](https://www.mongodb.com/docs/manual/core/indexes/index-types/index-text/text-index-properties/)
