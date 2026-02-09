with agg as (
SELECT
  PARSE_DATE('%Y%m%d', event_date) AS event_date,
  event_name,
  event_params,
  device.language AS device_language,
  device.web_info.hostname AS hostname,
  geo.country AS country,
  session_traffic_source_last_click.manual_campaign.campaign_name AS utm_campaign,
  session_traffic_source_last_click.manual_campaign.source AS utm_source,
  session_traffic_source_last_click.manual_campaign.medium AS utm_medium,
  session_traffic_source_last_click.manual_campaign.term AS utm_term,
  session_traffic_source_last_click.manual_campaign.content AS utm_content,
  count(*) as pageviews
FROM `marketing-315019.analytics_280680270.events_*`
where 
  _TABLE_SUFFIX BETWEEN FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 12 MONTH))
  AND FORMAT_DATE('%Y%m%d', CURRENT_DATE())
  AND event_name IN ('page_view')
group by 
  event_date,
  event_name,
  event_params,
  device.language,
  device.web_info.hostname,
  geo.country,
  session_traffic_source_last_click.manual_campaign.campaign_name,
  session_traffic_source_last_click.manual_campaign.source,
  session_traffic_source_last_click.manual_campaign.medium,
  session_traffic_source_last_click.manual_campaign.term,
  session_traffic_source_last_click.manual_campaign.content
order by pageviews desc
),

params as (
select
  agg.event_date,
  agg.event_name,
  MAX(IF(ep.key = 'page_location', ep.value.string_value, NULL)) AS url,
  MAX(IF(ep.key = 'page_title', ep.value.string_value, NULL)) AS page_title,
  SUM(IF(ep.key = 'engagement_time_msec', ep.value.int_value, 0)) AS engagement_time_msec,
  agg.device_language,
  agg.hostname,
  agg.country,
  CASE
  WHEN REGEXP_CONTAINS(agg.utm_campaign, '^[0-9]') AND NOT REGEXP_CONTAINS(agg.utm_campaign, '^2022') AND NOT REGEXP_CONTAINS(agg.utm_campaign, '^2023') AND NOT REGEXP_CONTAINS(agg.utm_campaign,    '^2024') THEN SUBSTR(agg.utm_campaign, 1, 4)
  ELSE '0000'
  END AS campaign_id,
  agg.utm_campaign,
  agg.utm_source,
  agg.utm_medium,
  agg.utm_term,
  agg.utm_content,
  agg.pageviews as pageviews
from agg,
  UNNEST(agg.event_params) AS ep
group by 
  agg.event_date,
  agg.event_name,
  agg.event_params,
  agg.device_language,
  agg.hostname,
  agg.country,
  agg.utm_campaign,
  agg.utm_source,
  agg.utm_medium,
  agg.utm_term,
  agg.utm_content,
  agg.pageviews
)

select
*
from params p
limit 100