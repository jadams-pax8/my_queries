with attendees as (
    with partners as (
    SELECT
    dp.partner_key,
    dp.partner_id,
    dp.partner_uuid,
    dp.partner_name,
    dp.partner_business_unit_code,
    dp.partner_business_unit_name,
    dp.partner_segment,
    dp.partner_potential_segment,
    dp.partner_industry,
    dp.partner_billing_country,
    dp.partner_payment_type_funding,
    dp.partner_revenue_tier,
    dp.partner_revenue_tier_description as voyager_tier,
    dp.partner_created_date,
    dp.partner_is_deleted,
    dp.partner_is_test,
    dp.partner_payment_term_in_days,
    MAX(CASE WHEN dpa.partner_attr_name = 'billing_city' THEN dpa.partner_attr_value END) AS billing_city,
    MAX(CASE WHEN dpa.partner_attr_name = 'billing_country' THEN dpa.partner_attr_value END) AS billing_country,
    MAX(CASE WHEN dpa.partner_attr_name = 'billing_postal_code' THEN dpa.partner_attr_value END) AS billing_postal_code,
    MAX(CASE WHEN dpa.partner_attr_name = 'billing_state' THEN dpa.partner_attr_value END) AS billing_state,
    MAX(CASE WHEN dpa.partner_attr_name = 'billing_street' THEN dpa.partner_attr_value END) AS billing_street,
    MAX(CASE WHEN dpa.partner_attr_name = 'billing_street_2' THEN dpa.partner_attr_value END) AS billing_street_2,
    MAX(CASE WHEN dpa.partner_attr_name = 'domain' THEN dpa.partner_attr_value END) AS domain,
    MAX(CASE WHEN dpa.partner_attr_name = 'first_positive_recurring_revenue_date' THEN dpa.partner_attr_value END) AS first_positive_recurring_revenue_date,
    MAX(CASE WHEN dpa.partner_attr_name = 'number_of_employees' THEN dpa.partner_attr_value END) AS number_of_employees,
    MAX(CASE WHEN dpa.partner_attr_name = 'partner_activated_date' THEN dpa.partner_attr_value END) AS partner_activated_date,
    MAX(CASE WHEN dpa.partner_attr_name = 'partner_is_activated' THEN dpa.partner_attr_value END) AS partner_is_activated,
    MAX(CASE WHEN dpa.partner_attr_name = 'projected_account_segmentation' THEN dpa.partner_attr_value END) AS projected_account_segmentation,
    MAX(CASE WHEN dpa.partner_attr_name = 'salesforce_account_id' THEN dpa.partner_attr_value END) AS salesforce_account_id,
    MAX(CASE WHEN dpa.partner_attr_name = 'salesforce_cam_user_id' THEN dpa.partner_attr_value END) AS salesforce_cam_user_id,
    MAX(CASE WHEN dpa.partner_attr_name = 'territory' THEN dpa.partner_attr_value END) AS territory
    FROM
    dwh.dim_partner dp
    LEFT JOIN
    dwh.dim_partner_attribute dpa ON dp.partner_uuid = dpa.partner_uuid
    and dpa.is_latest is true
    WHERE
    dp.is_current = true
    and partner_is_deleted is not true
    and partner_is_test is not true
    GROUP BY
    dp.partner_key,
    dp.partner_id,
    dp.partner_uuid,
    dp.partner_name,
    dp.partner_business_unit_code,
    dp.partner_business_unit_name,
    dp.partner_segment,
    dp.partner_potential_segment,
    dp.partner_industry,
    dp.partner_billing_country,
    dp.partner_payment_type_funding,
    dp.partner_revenue_tier,
    dp.partner_revenue_tier_description,
    dp.partner_created_date,
    dp.partner_is_deleted,
    dp.partner_is_test,
    dp.partner_payment_term_in_days
    ),

    attendees as (
        SELECT 
            distinct
            leads.id as leadid,
            leads.sfdcaccountid,
            mpm.statusname,
            leads.cventregistrationtype,
            mpm.program
        FROM
            marketo.leads
        JOIN 
            marketo.program_members mpm ON leads.id = mpm.leadid 
        WHERE
            mpm.program in (
                'EV-2024-06-Beyond-NA-1116'
                --'EV-2025-06-Beyond-NA-2208'
                )
        AND 
            mpm.statusname in ('Attended')
        AND 
            ((leads.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (leads.cventregistrationtype is null)))
        -- ((leads.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') OR (leads.cventregistrationtype is null)))
    )

    select
    distinct p.partner_id,
    p.partner_key,
    a.sfdcaccountid,
    p.salesforce_account_id,
    p.partner_uuid,
    p.partner_name,
    p.partner_billing_country,
    p.voyager_tier,
    p.partner_segment
    from attendees a
    join partners p on p.salesforce_account_id = a.sfdcaccountid
    group by 1,2,3,4,5,6,7,8,9
),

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
    fopme.subscription_uuid,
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
    prod.product_id,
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
    sum(fopme.exp_pax8_net_recurring_bookings_no_modifier) as exp_pax8_net_recurring_bookings_no_modifier,
    ROUND(
      SUM(
        CAST(fopme.pax8_gross_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_gross_bookings_USD,
    ROUND(
      SUM(
        CAST(fopme.pax8_net_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_net_bookings_USD,
    -- SUM(fopme.pax8_gross_recurring_bookings) AS pax8_gross_recurring_bookings,
    -- SUM(fopme.pax8_net_recurring_bookings) AS pax8_net_recurring_bookings,
    ROUND(
      SUM(
        CAST(fopme.pax8_gross_recurring_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_gross_recurring_bookings_USD,
    ROUND(
      SUM(
        CAST(fopme.pax8_net_recurring_bookings AS DECIMAL(38, 10)) * CAST(cur.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_net_recurring_bookings_USD
FROM mart_sales.fact_order_provision_by_month_Exp fopme
LEFT JOIN dwh.dim_employee demp ON fopme.employee_key_solution_consultant = demp.employee_key
JOIN attendees par ON par.partner_uuid = fopme.partner_uuid
LEFT JOIN dwh.dim_product prod ON prod.product_key = fopme.product_key
LEFT JOIN dwh.dim_currency c
    ON c.currency_key = fopme.currency_key
LEFT JOIN latest_currency cur
    ON cur.source_iso_code = c.currency_api_code
LEFT JOIN dwh.dim_customer dc ON dc.customer_key = fopme.customer_key
LEFT JOIN dwh.dim_vendor ven ON ven.vendor_key = fopme.vendor_key 
WHERE fopme.order_provision_month BETWEEN '2023-01-01' AND '2024-12-31'
  AND fopme.order_line_item_is_voided IS FALSE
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
    fopme.subscription_uuid,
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
    prod.product_id,
    prod.product_display_name,
    fopme.vendor_key,
    ven.vendor_name,
    fopme.customer_key,
    dc.customer_name,
    cur.source_iso_code,
    cur.destination_iso_code,
    cur.exchange_rate
),

first_time_product_purchases AS (
    SELECT
        partner_id,
        product_id,
        MIN(order_provision_month) AS first_purchase_date
    FROM
        rev
    GROUP BY
        partner_id, product_id
    HAVING
        DATE_TRUNC('month', MIN(order_provision_month)) IN (
            DATE '2024-06-01', 
            DATE '2024-07-01', 
            DATE '2024-08-01',
            DATE '2024-09-01',
            DATE '2024-10-01',
            DATE '2024-11-01'
        )
)

select
rev.*,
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
JOIN first_time_product_purchases f
    ON rev.partner_id = f.partner_id
    AND rev.product_id = f.product_id
--where partner_billing_country in ('ID')
WHERE salesforce_account_id IN (
  SELECT DISTINCT sfdcaccountid
  FROM attendees
)
order by partner_uuid desc, product_key