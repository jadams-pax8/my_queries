select
	day,
	clicks,
	impressions,
	costs,
	source,
	campaign_id,
	campaign_name,
	conversions,
	ad_id,
	'N/A' as region_abbr,
	case
		when targeting like 'UK' then 'UK&I'
		when targeting like 'BALTICS' then 'Baltics'
		when targeting like 'BENELUX' then 'Benelux'
		When targeting like 'DACH' then 'Dach'
		when targeting like 'FRANCE' then 'Western Europe'
		when targeting like 'FI' then 'Nordic'
		when targeting like 'Global' then 'N/A'
		when targeting like 'NORDIC%' then 'Nordic'
		when targeting like 'SGMYNZPH' then 'ASEAN'
		when targeting like 'SGMYPH' then 'ASEAN'
		else 'N/A'
	end as sub_area_abbr,
	case
		when targeting like 'UK' then 'GB'
		when targeting like 'UK&I' then 'GB'
		when targeting like 'UKI' then 'GB'
		When targeting like 'US/CA' then 'US'
		when targeting like 'BALTICS' then 'LV'
		when targeting like 'BENELUX' then 'BE'
		When targeting like 'DACH' then 'DE'
		when targeting like 'FRANCE' then 'FR'
		when targeting like 'Global' then 'N/A'
		when targeting like 'NORDIC%' then 'SE'
		when targeting like 'SGMYNZPH' then 'SG'
		when targeting like 'SGMYPH' then 'SG'
		when targeting like 'ASIA' then 'SG'
		when targeting like 'ANZ' then 'AU'
		else targeting
	end as country_code,
	audience_name,
	case 
	 when conversion_schedule_a_call is null then 0
	 else conversion_schedule_a_call
	end as conversion_schedule_a_call,
	case 
	 when conversion_schedule_a_demo is null then 0
	 else conversion_schedule_a_demo
	end as conversion_schedule_a_demo,
	case 
	 when conversion_partner_signup is null then 0
	 else conversion_partner_signup
	end as conversion_partner_signup, 
	case 
	 when conversion_peer_group is null then 0
	 else conversion_peer_group
	end as conversion_peer_group, 
	case 
	 when conversion_event_registration is null then 0
	 else conversion_event_registration
	end as conversion_event_registration,
	case 
	 when conversion_guide_download is null then 0
	 else conversion_guide_download
	end as conversion_guide_download
from (

-- Google Ads Data
select
	adverity.google_creative.day as day,
	adverity.google_creative.clicks as clicks,
	adverity.google_creative.impressions as impressions,
	round(adverity.google_creative.costs,2) as costs, 
	adverity.google_creative.source as source,
	case
    when adverity.google_creative.campaign_id = 0 then '0000'
    else adverity.google_creative.campaign_id
    end as campaign_id,
	adverity.google_creative.campaign_name as campaign_name,
	adverity.google_creative.conversions as conversions,
	adverity.google_creative.ad_id as ad_id,
	adverity.google_creative.adset_targeting as targeting,
	adverity.google_creative.audience_name as audience_name,
    sum(adverity.google_conversions.conversion_schedule_a_call) as conversion_schedule_a_call,
    sum(adverity.google_conversions.conversion_schedule_a_demo) as conversion_schedule_a_demo,
	sum(adverity.google_conversions.conversion_partner_signup) as conversion_partner_signup, 
	sum(adverity.google_conversions.conversion_peer_group) as conversion_peer_group, 
	sum(adverity.google_conversions.conversion_event_registration) as conversion_event_registration, 
	sum(adverity.google_conversions.conversion_guide_download) as conversion_guide_download
from 
	adverity.google_creative 
left join 
	adverity.google_conversions  using (ad_id,day)
group by 1,2,3,4,5,6,7,8,9,10,11

-- Join LinkedIn Data
union all
select
	adverity.linkedin_creative.day as day,
	adverity.linkedin_creative.clicks as clicks,
	adverity.linkedin_creative.impressions as impressions,
	round(adverity.linkedin_creative.costs,2) as costs, 
	adverity.linkedin_creative.source as source,
	adverity.linkedin_creative.campaign_id as campaign_id,
	adverity.linkedin_creative.campaign_name as campaign_name,
	adverity.linkedin_creative.conversions as conversions,
	adverity.linkedin_creative.ad_id as ad_id,
	adverity.linkedin_creative.adset_target as targeting,
	adverity.linkedin_creative.audience_name as audience_name,
	sum(adverity.linkedin_conversions.conversion_schedule_a_call) as conversion_schedule_a_call, 
	sum(adverity.linkedin_conversions.conversion_schedule_a_demo) as schedule_a_demo, 
	sum(adverity.linkedin_conversions.conversion_partner_signup) as conversion_partner_signup, 
	sum(adverity.linkedin_conversions.conversion_peer_group) as conversion_peer_group, 
	sum(adverity.linkedin_conversions.conversion_event_registration) as conversion_event_registration, 
	sum(adverity.linkedin_conversions.conversion_guide_download) as conversion_guide_download
from 
	adverity.linkedin_creative
left join 
	adverity.linkedin_conversions using (ad_id,day)
group by 1,2,3,4,5,6,7,8,9,10,11

-- Join Rollworks Data
union all 
select
	day,
	clicks,
	impressions,
	round(costs,2) as costs,
	source,
	campaign_id,
	campaign_name,
	conversions,
	ad_id,
	adset_target as targeting,
	audience_name,
    conversion_schedule_a_call, 
	conversion_schedule_a_demo,
	conversion_partner_signup, 
	conversion_peer_group,
	conversion_event_registration,
	conversion_guide_download
from
	adverity.mailgun_rollworks

-- Join Reddit Data
union all 
select
	day,
	clicks,
	impressions,
	round(costs,2) as costs,
	source,
	campaign_id,
	campaign_name,
	conversions,
	ad_id,
	adset_targeting as targeting,
	audience_name,
    conversion_schedule_a_call, 
	conversion_schedule_a_demo,
	conversion_partner_signup, 
	conversion_peer_group,
	conversion_event_registration,
	0 as conversion_guide_download
from
	adverity.reddit_ads

-- Join Facebook Data
union all	
select
	day,
	clicks,
	impressions,
	round(costs,2) as costs,
	source,
	campaign_id,
	campaign_name,
	conversions,
	ad_id,
	adset_targeting as targeting,
	audience_name,
    0 as conversion_schedule_a_call, 
	cast(conversion_schedule_a_demo as float),
	cast(conversion_partner_signup as float), 
	0 as conversion_peer_group,
	0 as conversion_event_registration,
	0 as conversion_guide_download
from
	adverity.facebook_ads

-- Join Xing Data
union all	
select
	day,
	clicks,
	impressions,
	round(costs,2) as costs,
	source,
	campaign_id,
	campaign_name,
	0 as conversions,
	ad_id,
	
	adset_targeting as targeting,
	audience_name,
    0 as conversion_schedule_a_call, 
	0 as conversion_schedule_a_demo,
	0 as conversion_partner_signup, 
	0 as conversion_peer_group,
	0 as conversion_event_registration,
	0 as conversion_guide_download
from
	adverity.xing
) 
order by day desc