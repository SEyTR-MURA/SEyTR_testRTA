% Caso guiado 1 de U5-S3: tres tareas y un mutex que usan la tarea 1 y la
% tarea 3. Datos inventados para el problema, en ms.
% La sección crítica de la tarea 1 (1 ms) no cambia el resultado: el bloqueo
% de una tarea solo depende de las secciones de las de menos prioridad.
% Resultado esperado: B = 2, 2 y 0; R = 4, 8 y 24 ms, las tres cumplen.
addpath(fileparts(fileparts(mfilename('fullpath'))));
t = struct('Nombre', {'tarea 1', 'tarea 2', 'tarea 3'}, ...
           'C', {2, 4, 10}, 'T', {10, 15, 40}, 'D', {10, 15, 40}, ...
           'P', {3, 2, 1}, 'SC', {1, 0, 2});
testRTA(t, 'traza', true);

% Pregunta: la sección crítica de la tarea 3 pasa de 2 a x ms, y su tiempo de
% cómputo crece lo mismo (C3 = 8 + x). ¿Qué tarea deja de cumplir primero?
fprintf('\nSección crítica de la tarea 3 de 2 a 10 ms:\n');
for x = 2:10
    t(3).SC = x;
    t(3).C = 8 + x;
    fprintf('\nx = %d ms\n', x);
    testRTA(t);
end
