with attendees as (
SELECT
    mpm.leadid,
    mpm.membershipdate,
    mpm.program,
    mpm.programid,
    mpm.statusname,
    l.cventregistrationtype,
    l.sfdcaccountid
FROM
    marketo.program_members mpm 
JOIN 
    marketo.leads AS l ON l.id = mpm.leadid
WHERE
    mpm.program in (
        'EV-2025-06-Beyond-NA-2208'
        --'EV-2024-06-Beyond-NA-1116'
        --'EV-2024-10-Beyond-EMEA-1863', 
        --'EV-2025-10-Beyond-EMEA-2576'
        )
AND 
    mpm.statusname in ('Attended')
AND 
    ((l.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (l.cventregistrationtype is null)))
   -- ((leads.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') OR (leads.cventregistrationtype is null)))
),

partners as (
select 
*
from (
select
    dp.partner_key,
    dp.partner_id,
    dp.partner_uuid,
    dp.partner_name,
    dp.partner_segment,
    dp.partner_potential_segment,
    dp.partner_industry,
    dp.partner_billing_country,
    dp.partner_revenue_tier_description as voyager_tier,
    dp.partner_created_date,
    att.partner_attr_name,
    att.partner_attr_value
from dwh.dim_partner dp
join dwh.dim_partner_attribute att on dp.partner_uuid = att.partner_uuid
where 
    partner_is_test = false 
    and partner_is_deleted IS FALSE
) pivot (
  max(partner_attr_value)
  for partner_attr_name in
  ('salesforce_account_id', 'salesforce_cam_user_id')
)),

latest_currency AS (
  SELECT *
  FROM dwh.fact_currency_exchange_rate_by_day fcerbd
  WHERE destination_iso_code = 'USD'
  AND day = (
  SELECT MAX(day)
  FROM dwh.fact_currency_exchange_rate_by_day
  WHERE destination_iso_code = 'USD'
)),

rev as (
SELECT 
    fopm.partner_key,
    par.partner_key,
    par.partner_uuid,
    par.partner_id,
    par.salesforce_account_id,
    fopm.customer_key,
    fopm.product_key,
    fopm.order_id,
    fopm.order_provision_month,
    SUM(fopm.order_line_item_quantity) AS order_line_item_quantity,
    sum(fopm.partner_gross_bookings) as partner_gross_bookings,
    sum(fopm.partner_net_bookings) as partner_net_bookings,
    sum(fopm.pax8_gross_bookings) as pax8_gross_bookings,
    sum(fopm.pax8_net_bookings) as pax8_net_bookings,
    ROUND(
      SUM(
        CAST(fopm.pax8_gross_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_gross_bookings_USD,
    ROUND(
      SUM(
        CAST(fopm.pax8_net_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_net_bookings_USD,
    SUM(fopm.pax8_gross_recurring_bookings) AS pax8_gross_recurring_bookings,
    SUM(fopm.pax8_net_recurring_bookings) AS pax8_net_recurring_bookings,
    ROUND(
      SUM(
        CAST(fopm.pax8_gross_recurring_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_gross_recurring_bookings_USD,
    ROUND(
      SUM(
        CAST(fopm.pax8_net_recurring_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_net_recurring_bookings_USD,
    fopm.provision_end_date,
    fopm.provision_start_date,
    cur.source_iso_code,
    cur.destination_iso_code,
    cur.exchange_rate,
    prod.product_display_name AS product_name,
    COUNT(fopm.order_id) AS order_id_count,
    fopm.order_line_item_uuid,
    fopm.order_line_item_is_trial,
    fopm.order_line_item_is_cancelled,
    fopm.rate_plan,
    par.partner_name,
    dc.customer_name,
    par.partner_billing_country,
    par.voyager_tier,
    par.partner_segment,
    fopm.vendor_key,              
    ven.vendor_name               
FROM dwh.fact_order_provision_by_month fopm
LEFT JOIN dwh.dim_employee demp ON fopm.employee_key_solution_consultant = demp.employee_key
JOIN partners par ON par.partner_key = fopm.partner_key
LEFT JOIN dwh.dim_product prod ON prod.product_key = fopm.product_key
LEFT JOIN dwh.dim_currency c
    ON c.currency_key = fopm.currency_key
LEFT JOIN latest_currency cur
    ON cur.source_iso_code = c.currency_api_code
LEFT JOIN dwh.dim_customer dc ON dc.customer_key = fopm.customer_key
LEFT JOIN dwh.dim_vendor ven ON ven.vendor_key = fopm.vendor_key 
WHERE fopm.order_provision_month BETWEEN '2025-05-01' AND '2025-10-31'
  AND fopm.order_line_item_is_voided IS NOT TRUE
  AND NOT prod.product_is_custom
  AND NOT prod.product_is_deleted
GROUP BY 
    fopm.partner_key,
    par.partner_key,
    par.partner_uuid,
    par.partner_id,
    par.salesforce_account_id,
    fopm.customer_key,
    fopm.product_key,
    fopm.order_id,
    fopm.order_provision_month,
    fopm.provision_end_date,
    fopm.provision_start_date,
    cur.source_iso_code,
    cur.destination_iso_code,
    cur.exchange_rate,
    prod.product_display_name,
     fopm.order_line_item_uuid,
    fopm.order_line_item_is_trial,
    fopm.order_line_item_is_cancelled,
    par.partner_name,
    dc.customer_name,
    par.partner_billing_country,
    par.voyager_tier,
    par.partner_segment,
    fopm.vendor_key,    
    ven.vendor_name
)

select
*,
CASE
    WHEN vendor_name in (
'1Password',
'Acronis',
'Auvik',
'AWS',
'Axcient ',
'Bitdefender',
'BitTitan',
'Blackpoint Cyber',
'Breach Secure Now',
'Checkpoint',
'Cloud Contracts 365',
'Commvault',
'Compliance Scorecard',
'ConnectSecure',
'ConnectWise',
'Crewhu',
'CrowdStrike',
'CyberFOX',
'CyberQP',
'Cynomi',
'CYRISMA',
'DefensX',
'DNSFilter',
'Domotz',
'Dropsuite',
'Egnyte',
'Exclaimer',
'Flexpoint',
'FoxIT',
'GoTo',
'Guardz',
'Halcyon',
'Horizon3.ai',
'Hornet Security',
'IONOS by 1&1',
'Ironscales',
'Itagree',
'Keeper Security',
'LastPass',
'Liongard',
'Microsoft',
'MSPbots',
'MSPCFO',
'N-able Passportal',
'Nerdio',
'Netwrix',
'Nord Security',
'Opentext',
'Pax8',
'Pax8 Academy',
'Phin Security',
'Proofpoint',
'Red Sift',
'Redstor',
'Rewst',
'Sectigo',
'SentinelOne',
'Sophos',
'SuperOps',
'Threatdown Powered by Malwarebytes',
'Todyl',
'TrendMicro',
'Trugrid',
'Trunorth Dynamics',
'Tungsten Automation',
'usecure',
'Valimail',
'Veeam',
'wasabi',
'Watchguard',
'Zero Networks'
) THEN 'Sponsored'
ELSE 'Did Not Sponsor'
END as sponsorship
from rev
--where partner_billing_country in ('ID')
order by partner_uuid desc, product_key
WHERE salesforce_account_id IN (
  SELECT DISTINCT sfdcaccountid
  FROM attendees
)
limit 100