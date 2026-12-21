% =========================================================================
% PROYECTO: Sistema Inteligente de Gestion Energetica (SIGE) - Reto 3
% ARCHIVO:  control_sige_reto3.m
% CURSO:    Software para Ingenieria (203036A_2205) - UNAD
% AUTOR:    Leonardo Forero Molina
% DESCRIPCION: Algoritmo de control de flujo y prioridad de cargas (Load
%              Shedding) sobre un ciclo horario de 24 horas.
% =========================================================================

% Limpia la ventana de comandos, las variables en memoria y cierra figuras
clc; clear; close all;

% Opcional: descomentar la linea siguiente si deseas fijar los numeros
% aleatorios para que el reporte sea exactamente igual en cada ejecucion
% rng(42);

% -------------------------------------------------------------------------
% 1. VECTORES DE 24 HORAS HEREDADOS DEL RETO 2
% -------------------------------------------------------------------------

% Define el vector fila del tiempo para las 24 horas del dia
horas = 1:24;

% Inicializa en cero el vector de generacion solar (24 posiciones, kW)
P_solar = zeros(1, 24);

% Recorre las horas diurnas (6 a 18) para modelar la curva solar
for i = 6:18
    % Calcula la potencia solar mediante funcion seno con pico de 25 kW a las 12 h
    P_solar(i) = 25 * sin(pi * (i - 6) / 12);
end

% Simula la generacion eolica aleatoria en 24 horas (maximo nominal de 15 kW)
P_eolica = 15 * rand(1, 24);

% Suma elemento a elemento las fuentes renovables para obtener la generacion total
P_total = P_solar + P_eolica;

% Inicializa en cero el vector de demanda energetica de la comunidad (kW)
P_demanda = zeros(1, 24);

% Asigna consumo minimo nocturno (horas 1-5 y 22-24) entre 2 kW y 4 kW
P_demanda([1:5, 22:24]) = 2 + (4 - 2) * rand(1, 8);

% Asigna consumo diurno moderado (horas 6-17) entre 6 kW y 10 kW
P_demanda(6:17) = 6 + (10 - 6) * rand(1, 12);

% Asigna el pico maximo de demanda (horas 18-21) en 15 kW
P_demanda(18:21) = 15;

% -------------------------------------------------------------------------
% 2. PARAMETROS INICIALES Y LIMITES DEL BANCO DE BATERIAS
% -------------------------------------------------------------------------

% Capacidad nominal total del banco de baterias en kWh
Capacidad_bat = 100;

% Estado de carga (SOC) inicial de seguridad del banco de baterias (%)
SOC = 50;

% Limite maximo permitido para evitar sobrecarga (%)
SOC_max = 100;

% Limite minimo absoluto para evitar vaciamiento profundo (%)
SOC_min = 0;

% Umbral superior de descarga: sobre 40% todos los servicios siguen activos
umbral_seguro = 40;

% Umbral critico: entre 40% y 20% se apaga alumbrado; <= 20% se apaga bombeo
umbral_alerta = 20;

% Inicializa vectores de almacenamiento historico para trazabilidad (24 h)
SOC_hist = zeros(1, 24);
balance_hist = zeros(1, 24);

% Inicializa contadores estadisticos para el resumen final de operacion
cont_superavit = 0;
cont_deficit = 0;
cont_alerta = 0;
cont_emergencia = 0;

% -------------------------------------------------------------------------
% 3. ENCABEZADO DEL REPORTE POR CONSOLA
% -------------------------------------------------------------------------

% Imprime el titulo principal y la linea separadora en la consola
fprintf('\n%s\n', repmat('=', 1, 118));
fprintf('REPORTE HORARIO DE CONTROL Y GESTION DE CARGAS DEL SIGE (SOC inicial: %.1f%% | Capacidad: %.0f kWh)\n', SOC, Capacidad_bat);
fprintf('%s\n', repmat('=', 1, 118));

% Imprime los encabezados alineados de cada columna de datos
fprintf('Hora | E_gen(kW) | E_dem(kW) | Balance(kW) | Condicion | SOC (%%) | Ruta       | Servicios (Activos / Suspendidos)\n');
fprintf('%s\n', repmat('-', 1, 118));

% -------------------------------------------------------------------------
% 4. BUCLE DE SIMULACION Y LOGICA DE DECISION AUTOMATIZADA (24 HORAS)
% -------------------------------------------------------------------------

% Itera hora por hora desde la hora 1 hasta la hora 24
for h = 1:length(horas)

    % Extrae la generacion hibrida total correspondiente a la hora actual (kW ~ kWh en 1 h)
    E_gen = P_total(h);

    % Extrae la demanda electrica total de la comunidad en la hora actual
    E_dem = P_demanda(h);

    % Calcula el balance instantaneo (positivo o cero: superavit; negativo: deficit)
    balance = E_gen - E_dem;

    % Evalua si la generacion hibrida cubre o supera la demanda de la comunidad
    if E_gen >= E_dem
        % Calcula el excedente energetico disponible para carga
        excedente = E_gen - E_dem;

        % Incrementa el SOC de forma proporcional a la capacidad del banco
        SOC = SOC + (excedente / Capacidad_bat) * 100;

        % Limita el SOC al maximo de 100% para proteger los equipos ante sobrecarga
        if SOC > SOC_max
            SOC = SOC_max;
        end

        % Actualiza etiquetas operativas: en superavit todos los servicios operan
        condicion = 'Superavit';
        ruta = 'Segura';
        servicios = 'Activos: Escuela, Bombeo, Alumbrado';

        % Incrementa el contador de horas en superavit
        cont_superavit = cont_superavit + 1;

    else
        % Calcula el faltante energetico que debe cubrir el banco de baterias
        faltante = E_dem - E_gen;

        % Reduce el SOC de forma proporcional a la energia extraida
        SOC = SOC - (faltante / Capacidad_bat) * 100;

        % Limita el SOC al minimo absoluto de 0% para evitar vaciamiento profundo
        if SOC < SOC_min
            SOC = SOC_min;
        end

        % Registra que el sistema se encuentra en condicion de deficit
        condicion = 'Deficit';

        % Incrementa el contador de horas en deficit
        cont_deficit = cont_deficit + 1;

        % Aplica las tres reglas jerarquicas de desconexion de cargas (Load Shedding)
        if SOC > umbral_seguro
            % Ruta Segura (SOC > 40%): mantiene energizados todos los servicios
            ruta = 'Segura';
            servicios = 'Activos: Escuela, Bombeo, Alumbrado';

        elseif SOC > umbral_alerta
            % Ruta de Alerta (40% >= SOC > 20%): suspende el alumbrado publico
            ruta = 'Alerta';
            servicios = 'Act: Escuela, Bombeo | Off: Alumbrado';

            % Incrementa el contador de horas en alerta
            cont_alerta = cont_alerta + 1;

        else
            % Ruta de Emergencia (SOC <= 20%): apaga bombeo y alumbrado; protege escuela
            ruta = 'Emergencia';
            servicios = 'Act: Escuela | Off: Bombeo, Alumbrado';

            % Incrementa el contador de horas en emergencia
            cont_emergencia = cont_emergencia + 1;
        end
    end

    % Guarda los resultados de la hora actual en los vectores historicos
    SOC_hist(h) = SOC;
    balance_hist(h) = balance;

    % Imprime la fila horaria del reporte con formato tabulado en la consola
    fprintf('%4d | %9.2f | %9.2f | %+11.2f | %-9s | %7.2f | %-10s | %s\n', ...
            h, E_gen, E_dem, balance, condicion, SOC, ruta, servicios);
end

% -------------------------------------------------------------------------
% 5. RESUMEN FINAL DE OPERACION EN CONSOLA
% -------------------------------------------------------------------------

% Imprime el pie de tabla con el consolidado estadistico del ciclo de 24 horas
fprintf('%s\n', repmat('-', 1, 118));
fprintf('RESUMEN: Superavit = %d h | Deficit = %d h | En Alerta = %d h | En Emergencia = %d h | SOC final = %.2f%%\n', ...
        cont_superavit, cont_deficit, cont_alerta, cont_emergencia, SOC);
fprintf('%s\n\n', repmat('=', 1, 118));