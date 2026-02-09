select
    CASE
        when geography_country = 'United States of America' then 'United States'
        when geography_country = 'Korea, Republic of' then 'South Korea'
        when geography_country = 'Korea, Democratic People''s Republic of' then 'North Korea'
        else geography_country
    end as country,
    geography_alpha2_code as country_code,
    geography_pax8_region_abbr as region_abbrev,
    geography_pax8_subregion_name as subregion,
    geography_pax8_area_name as area_name,
    geography_pax8_area_abbr as area_abbrev,
    geography_pax8_subarea_name as subarea_name,
    geography_pax8_subarea_abbr as subarea_abbrev
from dwh.dim_geography
where
    country not in ('Unknown')
    and subregion not in ('Latin America', 'Africa')

union 
select 
'Global' as country,
'GLBL' as country_code,
'AMER' as region_abbrev,
'North America' as subregion,
'United States' as area_name,
'USA' as area_abbrev,
Null as subarea_name,
Null as subarea_abbrev