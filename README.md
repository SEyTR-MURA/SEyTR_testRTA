# SEyTR_testRTA

Herramienta de MATLAB para el análisis de tiempo de respuesta de un conjunto de tareas con prioridades fijas y expropiación, en un procesador o en un núcleo. Acompaña a la unidad 5 de Sistemas Empotrados y de Tiempo Real. Es independiente de cualquier proyecto: la pinza con control de fuerza de la unidad es uno de sus casos de uso.

## Qué calcula

Para cada tarea i, de la de más prioridad a la de menos:

```
Ri = Ci* + Bi + suma_j ceil(Ri / Tj) * Cj*
```

- j recorre las tareas de más prioridad que i.
- C* = C + S. S es el tiempo que la tarea pasa suspendida dentro de una activación, por ejemplo esperando a un periférico. Se cuenta como cómputo, en su propia respuesta y en la interferencia que causa a las tareas de menos prioridad. Es la forma más sencilla de tratar las esperas y la más pesimista (Chen y otros, 2019, §4.1.1 y §4.2.1).
- Bi es el bloqueo: el tiempo que la tarea i puede esperar a tareas de menos prioridad. Cada tramo de cómputo puede sufrir su propio bloqueo, porque mientras la tarea espera se ejecutan tareas de menos prioridad que pueden tomar un mutex. Por eso Bi = Tramos × bi, con Tramos = 1 más el número de esperas de la activación.
- La ecuación se resuelve por iteración desde Ri = Ci* + Bi, hasta que Ri no cambia o pasa del plazo (Audsley y otros, 1993). La tarea cumple si Ri no pasa de su plazo Di.

**El bloqueo por tramo, bi.** Se da a mano o se calcula a partir de las secciones críticas de cada tarea:

- Con herencia de prioridad, una tarea de menos prioridad bloquea a la tarea i como mucho durante una de sus secciones críticas, y cada mutex la bloquea como mucho una vez (Sha, Rajkumar y Lehoczky, 1990). La herramienta suma, por un lado, la sección más larga de cada tarea de menos prioridad y, por otro, la sección más larga de cada mutex, y toma la menor de las dos sumas.
- Cuentan los mutex que usa la tarea i y los que usa alguna tarea de más prioridad que ella. Estos últimos dan el bloqueo indirecto: la tarea que retiene el mutex hereda una prioridad mayor que la de la tarea i y la expulsa.
- A eso se suma la sección no expropiable más larga de las tareas de menos prioridad. En ESP-IDF, una sección crítica inhibe las interrupciones del núcleo, y mientras dura nadie puede expulsar a la tarea que está dentro.

## Uso

```matlab
t = struct('Nombre', {'tarea 1', 'tarea 2', 'tarea 3'}, ...
           'C', {2, 4, 10}, 'T', {10, 15, 40}, 'D', {10, 15, 40}, ...
           'P', {3, 2, 1}, 'SC', {1, 0, 2});
r = testRTA(t, 'traza', true);
```

`testRTA` admite un vector de estructuras o una tabla de MATLAB con estas columnas. Todos los tiempos van en la misma unidad.

| Campo | Obligatorio | Qué es |
| --- | --- | --- |
| `Nombre` | Sí | Nombre de la tarea |
| `C` | Sí | Tiempo de cómputo en el peor caso de una activación |
| `T` | Sí | Periodo, o separación mínima entre activaciones |
| `D` | Sí | Plazo, contado desde la activación |
| `P` | Sí | Prioridad. Mayor número, más prioridad, como en FreeRTOS. No puede haber dos iguales |
| `S` | No | Tiempo suspendido dentro de una activación. Por omisión, 0 |
| `Tramos` | No | Tramos de cómputo de una activación. Por omisión, 1 |
| `SC` | No | Vector con la sección crítica más larga de la tarea en cada mutex, 0 si no lo usa. Misma longitud en todas las tareas |
| `NE` | No | Sección no expropiable más larga de la tarea. Por omisión, 0 |
| `b` | No | Bloqueo por tramo dado a mano. Sustituye al que se calcula con `SC` y `NE` |

Con `'traza', true` se escribe cada iteración. El resultado es un vector de estructuras con `Nombre`, `Cef` (C + S), `B`, `R`, `D`, `Cumple` e `Iteraciones`. `R` vale `Inf` cuando la iteración pasa del plazo.

## Límites

- Un solo procesador. En un microcontrolador de dos núcleos se analiza cada núcleo por separado, con las tareas fijadas a él. El análisis de un núcleo vale si las tareas sin afinidad que pueden ejecutarse en él tienen menos prioridad que todas las analizadas, y si lo que se comparte con el otro núcleo se cuenta como bloqueo.
- Activaciones sin *jitter*.
- El sobrecoste del sistema operativo (tick, cambios de contexto) no se suma aparte. Debe estar dentro de los tiempos de cómputo, como ocurre cuando se miden con las estadísticas de ejecución de FreeRTOS.
- Si una tarea tiene R mayor que su periodo, el resultado supone que cada activación encuentra terminada la anterior, y la herramienta lo avisa. El análisis con plazos mayores que el periodo queda fuera.
- Calcula solo la cota que cuenta las esperas como cómputo. Hay cotas más ajustadas, como tratar la espera de una tarea de más prioridad como un retraso en su liberación (Chen y otros, 2019, §4.2.3), que no implementa.
- El resultado es una cota del peor caso solo si los datos de entrada lo son. Con tiempos de cómputo medidos es una estimación.

## Ejemplos

En `ejemplos/`. Los datos de los dos primeros son inventados para el problema.

| Script | Qué analiza | Resultado esperado |
| --- | --- | --- |
| `ejemplo_u5s2.m` | Tres tareas sin bloqueo ni esperas, (C, T = D) = (3, 7), (3, 12) y (5, 20) ms | R = 3, 6 y 20 ms. Las tres cumplen |
| `caso1_u5s3.m` | Tres tareas, (C, T = D) = (2, 10), (4, 15) y (10, 40) ms, y un mutex que usan la tarea 1 y la 3, con una sección crítica de 2 ms en la 3 | B = 2, 2 y 0 ms; R = 4, 8 y 24 ms. La tarea 2 no usa el mutex y sufre bloqueo indirecto. Si la sección crítica de la tarea 3 pasa de 7 ms, la primera que deja de cumplir es la tarea 2 |
| `pinza.m` | Las cuatro tareas del control de la pinza en el núcleo 1 | Hay que rellenar las medidas de la placa, que están a `NaN` |

Los resultados esperados están calculados a mano con la ecuación y coinciden con lo que da la herramienta en Matlab R2025b y en GNU Octave 8.4. La cota de la herramienta se ha comparado además con un cálculo independiente en Python de las mismas ecuaciones para la pinza, en 200 combinaciones de parámetros, sin diferencias.

## Fuentes

- Audsley, N., Burns, A., Richardson, M., Tindell, K. y Wellings, A. J. (1993). Applying new scheduling theory to static priority pre-emptive scheduling. *Software Engineering Journal*, 8(5), 284–292. [doi:10.1049/sej.1993.0034](https://doi.org/10.1049/sej.1993.0034)
- Sha, L., Rajkumar, R. y Lehoczky, J. P. (1990). Priority inheritance protocols: an approach to real-time synchronization. *IEEE Transactions on Computers*, 39(9), 1175–1185. [doi:10.1109/12.57058](https://doi.org/10.1109/12.57058)
- Chen, J.-J., Nelissen, G., Huang, W.-H. y otros (2019). Many suspensions, many problems: a review of self-suspending tasks in real-time systems. *Real-Time Systems*, 55(1), 144–207. [doi:10.1007/s11241-018-9316-9](https://doi.org/10.1007/s11241-018-9316-9)
- [SEyTR_pinza_con_control_de_fuerza](https://github.com/SEyTR-MURA/SEyTR_pinza_con_control_de_fuerza)
