% Tareas del control de la pinza (SEyTR_pinza_con_control_de_fuerza), en el
% núcleo 1. Tiempos en ms.
%
% Los valores que faltan son medidas de la placa y están a NaN: el script no
% trae cifras inventadas. Se rellenan así:
%   C_V, C_A, C_T, C_P  máximo de cada tarea en «ctrl tiempos», en las tres
%                       situaciones del plan de pruebas;
%   S_A                 espera del lazo en las dos transacciones I2C, como
%                       mínimo 1,08 ms por el bus a 100 kHz;
%   S_T                 espera de la telemetría en la UART: prácticamente 0
%                       si nada más escribe en la UART, y algo más de 10 ms
%                       si hay otras escrituras;
%   b_V, b_A, b_T, b_P  bloqueo por tramo de cada tarea: la sección no
%                       expropiable más larga de una tarea de menos prioridad
%                       más la sección más larga con el mutex del estado de
%                       una tarea de menos prioridad.
%
% Las esperas se cuentan como cómputo, la forma más sencilla y la más
% pesimista. Cada tramo de cómputo cuenta su bloqueo: 1 en el vigilante, 3 en
% el lazo, 2 en la telemetría y 2 en el pulsador.
addpath(fileparts(fileparts(mfilename('fullpath'))));

C_V = NaN; C_A = NaN; C_T = NaN; C_P = NaN;
S_A = NaN; S_T = NaN;
S_P = 30;                       % antirrebote: vTaskDelay de 30 ticks de 1 ms
b_V = NaN; b_A = NaN; b_T = NaN; b_P = NaN;

datos = [C_V C_A C_T C_P S_A S_T b_V b_A b_T b_P];
if any(isnan(datos))
    error('pinza:datos', 'Faltan medidas: rellenar los valores a NaN.');
end

t = struct('Nombre', {'vigilante', 'apriete', 'telemetria', 'pulsador'}, ...
           'C', {C_V, C_A, C_T, C_P}, ...
           'T', {20, 10, 100, 29}, ...
           'D', {10, 10, 10, 40}, ...
           'P', {9, 8, 7, 6}, ...
           'S', {0, S_A, S_T, S_P}, ...
           'Tramos', {1, 3, 2, 2}, ...
           'b', {b_V, b_A, b_T, b_P});

% El plazo del pulsador es 40 ms menos el tiempo de respuesta del lazo (RT4).
% Primero se calcula R del lazo, sin escribir la tabla.
evalc('r = testRTA(t);');
if ~isfinite(r(2).R)
    error('pinza:lazo', 'El lazo no cumple su plazo: RT4 no se puede analizar.');
end
t(4).D = 40 - r(2).R;
% El pulsador tendrá siempre R > T (el antirrebote, 30 ms, pasa de su
% separación mínima, unos 29 ms), y testRTA lo avisa. El análisis supone que
% cada pulsación encuentra terminada la activación anterior.
fprintf('\nPlazo del pulsador: 40 - R del lazo = %g ms\n\n', t(4).D);
testRTA(t, 'traza', true);
