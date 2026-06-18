-- 1
-- 1.1 Total de registros
select
    count(*) as total_registros
from flights;

-- 1.2 Total de vuelos distintos
select
    count(distinct unique_identifier) as total_vuelos_distintos
from flights;

-- 1.3 Total de vuelos con mas de un regsitro
with vuelos as (
    select
        unique_identifier,
        count(*) as total_registros
    from flights
    group by 1
)
select
    count(unique_identifier) as vuelos_con_mas_de_un_registro
from vuelos
where total_registros > 1;



-- 2
-- Primero buscamos los vuelos con varios registros y después miramos todos los registros de algunos de esos vuelos para analizarlos y sacar concluciones.
select
    unique_identifier,
    count(*) as total_registros
from flights
group by 1
having count(*) > 1
order by total_registros desc
limit 10;

select *
from flights
where unique_identifier = 'AV-47-20211101-MAD-BOG';

select *
from flights
where unique_identifier = 'KL-1704-20240111-MAD-AMS';
-- Con estos dos vuelos con varios registros, podemos observar que la tabla almacena distintas versiones o estados del mismo vuelo a medida que se dispone de nueva información operativa, 
-- es decir, en ciertos resgistros de estos vuelos se actualizan datos como la hora real de salida y de llegada, los retrasos y el arrival_status.



-- 3
with quality_created_at as (
    select
        unique_identifier,
        count(distinct created_at) as total_created_at
    from flights
    group by 1
)
select
    count(unique_identifier) as vuelos_incorrectos
from quality_created_at
where total_created_at > 1;
-- Con esta primera query comproobamos que no se detectan vuelos con más de un valor distinto de created_at

select
    count(*) as registros_incorrectos
from flights
where updated_at < created_at;
-- Con esta vemos que no se detectan registros donde updated_at sea anterior a created_at



-- 4
create view vw_latest_flights as
with latest_flights as (
    select
        *,
        row_number() over (
            partition by unique_identifier
            order by updated_at desc nulls last
        ) as rn
    from flights
)
select *
from latest_flights
where rn = 1;



-- 5
with final as (
    select
        *,
        coalesce(local_departure, created_at) as effective_local_departure,
        coalesce(
            local_actual_departure,
            local_departure,
            created_at
        ) as effective_local_actual_departure,
        coalesce(local_arrival, created_at) as effective_local_arrival,
        coalesce(
            local_actual_arrival,
            local_arrival,
            created_at
        ) as effective_local_actual_arrival
    from vw_latest_flights
)
select *
from final;

with final as (
    select
        *,
        coalesce(local_departure, created_at) as effective_local_departure,
        coalesce(
            local_actual_departure,
            local_departure,
            created_at
        ) as effective_local_actual_departure
    from vw_latest_flights
)
select
    count(*) filter (
        where local_departure is null
    ) as local_departure_reconstruidos,
    count(*) filter (
        where local_actual_departure is null
    ) as local_actual_departure_reconstruidos
from final;



-- 6
-- Que estados de vuelo existen
select distinct
    arrival_status
from vw_latest_flights
order by 1;

-- Cuantos vuelos hay por cada estado
select
    arrival_status,
    count(*) as total_vuelos
from vw_latest_flights
group by 1
order by total_vuelos desc;

-- ¿Podrías decir qué significa las siglas de cada estado?
select
    arrival_status,
    round(avg(delay_mins),2) as avg_delay,
    min(delay_mins) as min_delay,
    max(delay_mins) as max_delay,
    count(*) as total_vuelos
from vw_latest_flights
group by 1
order by 5 desc;
-- Con esta query analizamos la relación entre arrival_status y delay_mins y se puede observa que:
-- DY tiene retrasos medios de 13,82 minutos, por lo que corresponde a vuelos retrasados 
-- OT tiene retrasos entre -5 y 0 minutos, indicando vuelos puntuales
-- EY presenta retrasos negativos entre -16 y -12 minutos, indicando vuelos adelantados
-- NS, CX no muestran datos de delay, pero por las siglas podria intuir que NS es "No Specified" o algo del estilo y CX podría significar "Cancelado"



-- 7
-- De qué país despegan los vuelos
select distinct
    air.country
from vw_latest_flights as fli
left join airports as air
on fli.departure_airport = air.airport_code
order by 1;

-- Cuántos vuelos despegan por país
select
    air.country,
    count(*) as total_vuelos
from vw_latest_flights as fli
left join airports as air
on fli.departure_airport = air.airport_code
group by 1
order by total_vuelos desc;

-- Comprobación para ver que aeropuertos provocan los NULL
select
    fli.departure_airport,
    count(*) as total_vuelos
from vw_latest_flights as fli
left join airports as air
    on fli.departure_airport = air.airport_code
where air.airport_code is null
group by 1
order by 2 desc;
-- Durante el análisis se detectan 43 vuelos cuyo aeropuerto de salida no tiene correspondencia en la tabla airports. Esto provoca que el país aparezca como NULL tras realizar el join.



-- 8
-- Cuál es el delay medio por país
select
    air.country,
    round(avg(fli.delay_mins), 2) as avg_delay,
    count(*) as total_vuelos
from vw_latest_flights as fli
left join airports as air
    on fli.departure_airport = air.airport_code
group by 1
order by avg_delay desc;

-- Cuál es la distribución de estados de vuelos por país
select
    air.country,
    fli.arrival_status,
    count(*) as total_vuelos
from vw_latest_flights as fli
left join airports as air
    on fli.departure_airport = air.airport_code
group by 1, 2
order by 1, 3 desc;

-- El análisis del retraso medio por país muestra que los vuelos con origen en Estados Unidos presentan los mayores problemas operativos, con un retraso medio de 12,71 minutos. Francia y España también muestran retrasos medios bastante altos
-- La distribución de estados confirma esta tendencia. En Francia y Estados Unidos predominan claramente los vuelos en estado DY (Delayed), mientras que en España existe una distribución más equilibrada entre vuelos retrasados y puntuales



-- 9
with flights_season as (
    select
        fli.unique_identifier,
        air.country,
        fli.delay_mins,
        extract(month from fli.local_departure) as month,
        case
            when extract(month from fli.local_departure) in (12,1,2) then 'Winter'
            when extract(month from fli.local_departure) in (3,4,5) then 'Spring'
            when extract(month from fli.local_departure) in (6,7,8) then 'Summer'
            when extract(month from fli.local_departure) in (9,10,11) then 'Autumn'
        end as season
    from vw_latest_flights as fli
    left join airports as air
        on fli.departure_airport = air.airport_code
)
select
    country,
    season,
    round(avg(delay_mins), 2) as avg_delay,
    count(*) as total_flights
from flights_season
group by 1,2
order by 1,2;
-- Analisando los paises por las estaciones, se muestra que la época del año sí parece influir en los retrasos de los vuelos. En general, se observa que las estaciones con mayor volumen de operaciones (por ejemplo España y Francia en verano) suelen concentrar mayores retrasos medios



-- 10
-- Con qué frecuencia se registran actualizaciones de cada vuelo
with flight_updates as (
    select
        unique_identifier,
        departure_airport,
        count(*) as total_updates
    from flights
    group by 1,2
)
select
    unique_identifier,
    departure_airport,
    total_updates
from flight_updates
order by total_updates desc;

-- Frecuencia media de actualización por aeropuerto de salida
with flight_updates as (
    select
        unique_identifier,
        departure_airport,
        count(*) as total_updates
    from flights
    group by 1,2
)
select
    air.airport_name,
    flight.departure_airport,
    round(avg(flight.total_updates), 2) as avg_updates,
    count(*) as total_flights
from flight_updates as flight
left join airports as air
    on flight.departure_airport = air.airport_code
group by 1,2
order by avg_updates desc;
-- Para analizar la frecuencia de actualización se calculó el número de registros asociados a cada vuelo y posteriormente se obtuvo la media por aeropuerto de salida
-- Se detecta tambien que varios aeropuertos aparecen sin información descriptiva (airport_name = NULL), lo que vuelve a indicar que la tabla de aeropuertos está incompleta respecto a los vuelos registrados en el dataset



-- 11
-- Crear el flag is_consistent
with validation as (
    select
        unique_identifier,
        airline_code,
        local_departure,
        departure_airport,
        arrival_airport,
        
        split_part(unique_identifier, '-', 1) as id_airline_code,
        split_part(unique_identifier, '-', 3) as id_local_departure,
        split_part(unique_identifier, '-', 4) as id_departure_airport,
        split_part(unique_identifier, '-', 5) = arrival_airport,
        
        case
            when split_part(unique_identifier, '-', 1) = airline_code
             and split_part(unique_identifier, '-', 3) = to_char(local_departure, 'YYYYMMDD')
             and split_part(unique_identifier, '-', 4) = departure_airport
             and split_part(unique_identifier, '-', 5) = arrival_airport
            then true
            else false
        end as is_consistent
    from vw_latest_flights
)
select *
from validation;

-- Cuantos vuelos no son consistentes
with validation as (
    select
        case
            when split_part(unique_identifier, '-', 1) = airline_code
             and split_part(unique_identifier, '-', 3) = to_char(local_departure, 'YYYYMMDD')
             and split_part(unique_identifier, '-', 4) = departure_airport
             and split_part(unique_identifier, '-', 5) = arrival_airport
            then true
            else false
        end as is_consistent
    from vw_latest_flights
)
select
    count(*) as total_inconsistent_flights
from validation
where is_consistent = false;

-- Nombre de la aerolinea y cuantos vuelos no consistentes tiene
with validation as (
    select
        airline_code,
        case
            when split_part(unique_identifier, '-', 1) = airline_code
             and split_part(unique_identifier, '-', 3) = to_char(local_departure, 'YYYYMMDD')
             and split_part(unique_identifier, '-', 4) = departure_airport
             and split_part(unique_identifier, '-', 5) = arrival_airport
            then true
            else false
        end as is_consistent
    from vw_latest_flights
)
select
    air.name as airline_name,
    count(*) as total_inconsistent_flights
from validation as val
left join airlines as air
    on val.airline_code = air.airline_code
where val.is_consistent = false
group by 1
order by 2 desc;

-- Se detectan 15 vuelos no consistentes respecto a la composicion del campo unique_identifier. Todos ellos pertenecen a la aerolinea Iberia