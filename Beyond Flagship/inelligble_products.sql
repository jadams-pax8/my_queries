-- Notes from 5/2 meeting: figure out how to keep CoC partners out of this. Ponder BoB and if it affects this. figure out a way to ensure the output is exactly what finance will need to upload. 
with 
eligible_products as 
(select
distinct p.id as product_id
, p.name as product_name
, rp.id as rate_plan_id -- there can be a lot of rate plans for one product depending on the different commitment terms and types etc. etc. 
, rp.name as rate_plan_name
, rp.checkout_code
, cur.api_code
, rp.term
, p.vendor
, round(1 - (r.wholesale_buy_rate / nullif(r.partner_buy_rate, 0)), 2) as margin
from cc.rate r
inner join cc.rate_plan rp on rp.id = r.rate_plan_id
left join cc.product p on p.id = rp.product_id 
inner join cc.currency cur on cur.id = rp.currency_id
where 
  p.is_custom is false -- custom products are nonsense and they have no place in this query. 
  and p.deleted is false -- don't want to see inactive products.
  and p.status = 'Active' -- Still don't want inactive products.
  and rp.term not in ('Annual', '2 Year', '3 Year', 'Trial') -- this ensures we aren't looking at any trials, annual, 2-year or 3-year up-front payments. Basically for all arrears products this is a non issue and they will show up as one-time. This mostly applies to entitlement products that we want to ensure aren't purchased
  and rp.end_date is null -- need only the most up to date rate plans.
  and rp.partner_id is null -- We are only looking at core rate plans for now. We don't want any partner or company-specific rate plans. If there is no partner or company ID then we know it is the core rate plan.
  and rp.company_id is null -- we don't want any partner or company-specific rate plans. If there is no partner or company ID then we know it is the core rate plan.
  and (p.vendor in -- make sure this list is up to date with every vendor that is eligible for a discount. 
(
'Acronis' -- data template id 916
, 'Auvik' -- data template id 7214
, 'Avanan'
, 'Axcient' -- data template id 1173
, 'Bitdefender' -- data template id 659
, 'Blackpoint Cyber' -- data template id 3159
, 'Breach Secure Now' -- data template id 583
, 'CYRISMA'
, 'CloudAlly' -- OpenText
, 'Commvault' -- data template id 6293
, 'Compliance Scorecard' -- data template id 8471
, 'ConnectSecure' -- data template id 1173
, 'ConnectWise' -- data template id 8312
, 'Crewhu'
, 'CrowdStrike' -- data template id 3552
, 'CyberFOX' -- data template id 3291
, 'CyberQP'
, 'Cynomi'
, 'DefensX'
, 'DNSFilter'
, 'Domotz'
, 'Dropsuite'
, 'Exclaimer'
, 'Flexpoint'
, 'GoTo'
, 'Guardz'
, 'Halcyon'
, 'Horizon3'
, 'IONOS by 1&1'
, 'Ironscales'
, 'Keeper Security'
, 'LastPass'
, 'Liongard'
, 'MSPCFO'
, 'MSPbots'
, 'N-able Passportal'
, 'Nerdio'
, 'Netwrix'
, 'Nord Security'
, 'Perimeter 81'
, 'Phin Security'
, 'Printix'
, 'Proofpoint'
, 'Red Sift'
, 'Redstor'
, 'Rewst'
, 'Sectigo'
, 'SentinelOne'
, 'SuperOps'
, 'Threatdown Powered by Malwarebytes'
, 'Todyl'
, 'TrendMicro'
, 'TruGrid'
, 'TruNorth Dynamics'
, 'usecure' -- NO
, 'Vade'
, 'Valimail'
, 'WatchGuard'
, 'Zero Networks')
or 
(p.vendor ilike '%microsoft%' and ( -- all private offer vendors are technically Microsoft products, so we need to bring in the product names for microsoft prodcuts.
p.name ilike 'Cloud Contracts 365 - Go' -- not going to work b/c it is all annual up front
or p.name ilike '%FoxIT%'
or p.name ilike '%ITagree%')
)
or
(p.vendor = 'Sophos' and p.name not ilike '%CoC') -- sophos has a whole host of CoC specific products, which we want to exclude for the purposes of this work
)
group by
1, 2, 3, 4, 5, 6, 7, 8, 9
having margin >= .25
order by p.vendor, p.name, cur.api_code, rp.name
)
select distinct ep.product_id
, ep.product_name
, ep.vendor
, ep.term
, ep.margin
from eligible_products ep
order by 
  ep.vendor
  , ep.product_name
;