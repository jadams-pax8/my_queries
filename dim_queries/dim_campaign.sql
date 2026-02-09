select
campaign_name,
campaign_id
from mart_marketing.dim_campaign
where is_current is true and campaign_source_system in ('Marketo')