% Ejemplo de U5-S2: tres tareas sin bloqueo ni esperas, asignación rate
% monotonic y plazo igual al periodo. Datos inventados para el ejemplo.
% Resultado esperado: R = 3, 6 y 20 ms, las tres cumplen.
addpath(fileparts(fileparts(mfilename('fullpath'))));
t = struct('Nombre', {'tarea 1', 'tarea 2', 'tarea 3'}, ...
           'C', {3, 3, 5}, 'T', {7, 12, 20}, 'D', {7, 12, 20}, 'P', {3, 2, 1});
testRTA(t, 'traza', true);
