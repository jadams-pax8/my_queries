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
    -- Partner info
    par.partner_key,
    par.partner_uuid,
    par.partner_id,
    par.salesforce_account_id,
    par.partner_name,
    par.partner_billing_country,
    par.voyager_tier,
    par.partner_segment,
    -- Order info
    fopme.order_uuid,
    fopme.order_id,
    fopme.order_line_item_id,
    fopme.order_line_item_uuid,
    fopme.subscription_id,
    fopme.order_provision_month::date,
    fopme.provision_start_date::date,
    fopme.provision_end_date::date,    
    fopme.order_line_item_created_ts::date as order_line_item_created_date,
    fopme.order_line_item_term_type,
    fopme.order_line_item_type,
    fopme.order_line_item_is_trial,
    fopme.order_line_item_is_cancelled,
    fopme.commitment_term,
    fopme.commitment_term_end_date::date,
    fopme.rate_plan_uuid,
    fopme.rate_plan_type,
    fopme.provision_type,
    -- Product info
    fopme.product_key,
    prod.product_display_name AS product_name,
    fopme.vendor_key,
    ven.vendor_name,
    -- Customer Info
    fopme.customer_key,
    dc.customer_name,
    -- Currency
    cur.source_iso_code,
    cur.destination_iso_code,
    cur.exchange_rate,
    -- Metrics
    COUNT(fopme.order_id) AS order_id_count,
    SUM(fopme.order_line_item_quantity) AS order_line_item_quantity,
    sum(fopme.partner_gross_bookings) as partner_gross_bookings,
    sum(fopme.partner_gross_recurring_bookings) as partner_gross_recurring_bookings,
    sum(fopme.partner_net_bookings) as partner_net_bookings,
    sum(fopme.partner_net_recurring_bookings) as partner_net_recurring_bookings,
    sum(fopme.exp_partner_net_recurring_bookings) as exp_partner_net_recurring_bookings,
    sum(fopme.exp_partner_net_recurring_bookings_no_modifier) as exp_partner_net_recurring_bookings_no_modifier,
    sum(fopme.pax8_gross_bookings) as pax8_gross_bookings,
    sum(fopme.pax8_gross_recurring_bookings) as pax8_gross_recurring_bookings,
    sum(fopme.pax8_net_bookings) as pax8_net_bookings,
    sum(fopme.pax8_net_recurring_bookings) as pax8_net_recurring_bookings,
    sum(fopme.exp_pax8_net_recurring_bookings) as exp_pax8_net_recurring_bookings,
    sum(fopme.exp_pax8_net_recurring_bookings_no_modifier) as exp_pax8_net_recurring_bookings_no_modifier
    -- ROUND(
    --   SUM(
    --     CAST(fopme.pax8_gross_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
    --   ), 2
    -- ) AS pax8_gross_bookings_USD,
    -- ROUND(
    --   SUM(
    --     CAST(fopme.pax8_net_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
    --   ), 2
    -- ) AS pax8_net_bookings_USD,
    -- SUM(fopme.pax8_gross_recurring_bookings) AS pax8_gross_recurring_bookings,
    -- SUM(fopme.pax8_net_recurring_bookings) AS pax8_net_recurring_bookings,
    -- ROUND(
    --   SUM(
    --     CAST(fopme.pax8_gross_recurring_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
    --   ), 2
    -- ) AS pax8_gross_recurring_bookings_USD,
    -- ROUND(
    --   SUM(
    --     CAST(fopme.pax8_net_recurring_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
    --   ), 2
    -- ) AS pax8_net_recurring_bookings_USD
FROM mart_sales.fact_order_provision_by_month_Exp fopme
LEFT JOIN dwh.dim_employee demp ON fopme.employee_key_solution_consultant = demp.employee_key
JOIN partners par ON par.partner_key = fopme.partner_key
LEFT JOIN dwh.dim_product prod ON prod.product_key = fopme.product_key
LEFT JOIN dwh.dim_currency c
    ON c.currency_key = fopme.currency_key
LEFT JOIN latest_currency cur
    ON cur.source_iso_code = c.currency_api_code
LEFT JOIN dwh.dim_customer dc ON dc.customer_key = fopme.customer_key
LEFT JOIN dwh.dim_vendor ven ON ven.vendor_key = fopme.vendor_key 
WHERE fopme.order_provision_month BETWEEN '2025-06-01' AND '2025-09-30'
  AND fopme.order_line_item_is_voided IS NOT TRUE
  AND NOT prod.product_is_custom
  AND NOT prod.product_is_deleted
GROUP BY 
    par.partner_key,
    par.partner_uuid,
    par.partner_id,
    par.salesforce_account_id,
    par.partner_name,
    par.partner_billing_country,
    par.voyager_tier,
    par.partner_segment,
    fopme.order_uuid,
    fopme.order_id,
    fopme.order_line_item_id,
    fopme.order_line_item_uuid,
    fopme.subscription_id,
    fopme.order_provision_month,
    fopme.provision_end_date,
    fopme.provision_start_date,
    fopme.order_line_item_created_ts::date,
    fopme.order_line_item_term_type,
    fopme.order_line_item_type,
    fopme.order_line_item_is_trial,
    fopme.order_line_item_is_cancelled,
    fopme.commitment_term,
    fopme.commitment_term_end_date,
    fopme.rate_plan_uuid,
    fopme.rate_plan_type,
    fopme.provision_type,
    fopme.product_key,
    prod.product_display_name,
    fopme.vendor_key,
    ven.vendor_name,
    fopme.customer_key,
    dc.customer_name,
    cur.source_iso_code,
    cur.destination_iso_code,
    cur.exchange_rate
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
WHERE salesforce_account_id IN (
  SELECT DISTINCT sfdcaccountid
  FROM attendees
)
order by partner_uuid desc, product_key
limit 100