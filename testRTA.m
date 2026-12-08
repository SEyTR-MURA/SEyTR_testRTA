function res = testRTA(tareas, varargin)
%TESTRTA Análisis de tiempo de respuesta con prioridades fijas y expropiación.
%
%   RES = TESTRTA(TAREAS) calcula el tiempo de respuesta en el peor caso de
%   cada tarea de un procesador (o de un núcleo) y lo compara con su plazo.
%
%   RES = TESTRTA(TAREAS, 'traza', true) escribe además cada iteración.
%
%   TAREAS es un vector de estructuras, una por tarea, con estos campos.
%   Todos los tiempos en la misma unidad.
%
%     Nombre   Texto con el nombre de la tarea.
%     C        Tiempo de cómputo en el peor caso de una activación.
%     T        Periodo, o separación mínima entre activaciones.
%     D        Plazo, contado desde la activación.
%     P        Prioridad. Mayor número, más prioridad, como en FreeRTOS.
%              Dos tareas no pueden tener la misma.
%
%   Campos opcionales. Si faltan, S y NE valen 0, Tramos vale 1, y SC y b
%   quedan vacíos (b vacío: el bloqueo se calcula con SC y NE):
%
%     S        Tiempo que la tarea pasa suspendida dentro de una activación
%              (esperas a un periférico, retardos). Se cuenta como cómputo:
%              en su propia respuesta y en la interferencia que causa.
%     Tramos   Número de tramos de cómputo de una activación: 1 más el
%              número de esperas. Cada tramo puede sufrir su propio bloqueo.
%     SC       Vector con la sección crítica más larga de la tarea en cada
%              mutex: SC(k) para el mutex k, 0 si no lo usa. Todas las
%              tareas deben tener SC de la misma longitud.
%     NE       Sección no expropiable más larga de la tarea (sección
%              crítica de ESP-IDF, interrupciones inhibidas).
%     b        Bloqueo por tramo dado a mano. Si existe y no está vacío,
%              sustituye al que se calcula con SC y NE.
%
%   Cálculo, para cada tarea i:
%
%     Ri = Ci* + Bi + suma_j ceil(Ri / Tj) * Cj*
%
%   donde j recorre las tareas de más prioridad, C* = C + S, y
%   Bi = Tramos_i * b_i. Se resuelve por iteración desde Ri = Ci* + Bi hasta
%   que Ri no cambia o pasa del plazo (Audsley y otros, 1993).
%
%   Bloqueo por tramo, con herencia de prioridad (Sha, Rajkumar y Lehoczky,
%   1990): una tarea de menos prioridad la bloquea como mucho durante una
%   sección crítica, y cada mutex la bloquea como mucho una vez. Pueden
%   bloquearla los mutex que usa ella o una tarea de más prioridad (el
%   segundo caso es el bloqueo indirecto). Se toma la menor de dos sumas:
%   por tareas de menos prioridad y por mutex. A eso se suma la sección no
%   expropiable más larga de las tareas de menos prioridad.
%
%   RES es un vector de estructuras ordenado por prioridad, con los campos
%   Nombre, Cef (C + S), B, R, D, Cumple e Iteraciones. R es Inf si la
%   iteración pasa del plazo.
%
%   Límites: un solo procesador; tareas independientes salvo por los mutex;
%   activaciones sin jitter. Si una tarea tiene R > T, el resultado supone
%   que cada activación encuentra terminada la anterior, y se avisa.

    traza = false;
    for k = 1:2:numel(varargin)
        switch lower(varargin{k})
            case 'traza'
                traza = logical(varargin{k+1});
            otherwise
                error('testRTA:opcion', 'Opción desconocida: %s', varargin{k});
        end
    end

    if isa(tareas, 'table')
        tareas = table2struct(tareas);
    end
    n = numel(tareas);
    tareas = completar(tareas);

    P = [tareas.P];
    if numel(unique(P)) < n
        error('testRTA:prioridad', 'Dos tareas tienen la misma prioridad.');
    end
    [~, orden] = sort(P, 'descend');
    tareas = tareas(orden);

    Cef = [tareas.C] + [tareas.S];
    T = [tareas.T];
    B = zeros(1, n);
    for i = 1:n
        B(i) = tareas(i).Tramos * bloqueo(tareas, i);
    end

    res = struct('Nombre', {}, 'Cef', {}, 'B', {}, 'R', {}, 'D', {}, ...
                 'Cumple', {}, 'Iteraciones', {});
    for i = 1:n
        D = tareas(i).D;
        R = Cef(i) + B(i);
        it = R;
        while R <= D
            Rn = Cef(i) + B(i) + sum(ceil(R ./ T(1:i-1)) .* Cef(1:i-1));
            it(end+1) = Rn; %#ok<AGROW>
            if Rn == R
                break
            end
            R = Rn;
        end
        if R > D
            R = Inf;
        end
        res(i).Nombre = tareas(i).Nombre;
        res(i).Cef = Cef(i);
        res(i).B = B(i);
        res(i).R = R;
        res(i).D = D;
        res(i).Cumple = R <= D;
        res(i).Iteraciones = it;
        if traza
            escribir_traza(tareas(i).Nombre, Cef(i), B(i), it, D);
        end
    end

    escribir_tabla(res);
    for i = 1:n
        if isfinite(res(i).R) && res(i).R > T(i)
            fprintf(['Aviso: %s tiene R > T. El resultado supone que cada ' ...
                     'activación encuentra terminada la anterior.\n'], ...
                    res(i).Nombre);
        end
    end
end

function tareas = completar(tareas)
    opcionales = {'S', 0; 'Tramos', 1; 'NE', 0; 'SC', []; 'b', []};
    for k = 1:size(opcionales, 1)
        campo = opcionales{k, 1};
        if ~isfield(tareas, campo)
            [tareas.(campo)] = deal(opcionales{k, 2});
        end
        for i = 1:numel(tareas)
            if isempty(tareas(i).(campo)) && ~isempty(opcionales{k, 2})
                tareas(i).(campo) = opcionales{k, 2};
            end
        end
    end
    m = max(arrayfun(@(t) numel(t.SC), tareas));
    for i = 1:numel(tareas)
        if isempty(tareas(i).SC)
            tareas(i).SC = zeros(1, m);
        elseif numel(tareas(i).SC) ~= m
            error('testRTA:SC', 'SC debe tener la misma longitud en todas las tareas.');
        end
    end
end

function bi = bloqueo(tareas, i)
% Bloqueo por tramo de la tarea i (tareas ordenadas por prioridad).
    if ~isempty(tareas(i).b)
        bi = tareas(i).b;
        return
    end
    n = numel(tareas);
    menos = i+1:n;
    if isempty(menos)
        bi = 0;
        return
    end
    SC = reshape([tareas.SC], [], n)';       % n x m
    if isempty(SC)
        bmutex = 0;
    else
        % Mutex que pueden bloquear a i: los que usa i o una de más prioridad.
        puede = any(SC(1:i, :) > 0, 1);
        SCm = SC(menos, puede);
        if isempty(SCm)
            bmutex = 0;
        else
            porTarea = sum(max(SCm, [], 2));
            porMutex = sum(max(SCm, [], 1));
            bmutex = min(porTarea, porMutex);
        end
    end
    bi = bmutex + max([tareas(menos).NE]);
end

function escribir_traza(nombre, Cef, B, it, D)
    fprintf('%s: C* = %g, B = %g, D = %g\n', nombre, Cef, B, D);
    fprintf('  inicio: R = %g\n', it(1));
    for k = 2:numel(it)
        fprintf('  iteración %d: R = %g\n', k-1, it(k));
    end
    if it(end) > D
        fprintf('  pasa del plazo\n');
    elseif numel(it) > 1 && it(end) == it(end-1)
        fprintf('  no cambia\n');
    end
end

function escribir_tabla(res)
    fprintf('%-12s %6s %6s %6s %6s  %s\n', 'Tarea', 'C+S', 'B', 'R', 'D', 'Resultado');
    for i = 1:numel(res)
        if res(i).Cumple
            txt = 'cumple';
        else
            txt = 'NO CUMPLE';
        end
        fprintf('%-12s %6g %6g %6g %6g  %s\n', res(i).Nombre, res(i).Cef, ...
                res(i).B, res(i).R, res(i).D, txt);
    end
end
