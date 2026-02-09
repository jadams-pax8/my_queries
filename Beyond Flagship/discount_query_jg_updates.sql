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
    dp.partner_revenue_tier_description,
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
                'EV-2025-06-Beyond-NA-2208'
                --'EV-2024-06-Beyond-NA-1116'
                )
        AND 
            mpm.statusname in ('Attended')
        AND 
            ((leads.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (leads.cventregistrationtype is null)))
        -- ((leads.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') OR (leads.cventregistrationtype is null)))
    )

    select
    distinct p.partner_id,
    a.sfdcaccountid,
    p.salesforce_account_id,
    p.partner_uuid,
    p.partner_name
    from attendees a
    join partners p on p.salesforce_account_id = a.sfdcaccountid
    group by 1,2,3,4,5
),

eligible_products as (
    -- Get all products that are eligible for discount (25%+ margin from eligible vendors)
    select
        distinct p.id as product_id
        , p.name as product_name
        , p.vendor as vendor_name
    from cc.rate r
    inner join cc.rate_plan rp on rp.id = r.rate_plan_id
    left join cc.product p on p.id = rp.product_id 
    inner join cc.currency cur on cur.id = rp.currency_id
    where 
        p.is_custom is false 
        and p.deleted is false 
        and p.status = 'Active' 
        and rp.term not in ('Annual', '2 Year', '3 Year', 'Trial')
        and rp.end_date is null 
        and rp.partner_id is null -- Only core rate plans for baseline eligibility
        and rp.company_id is null -- Only core rate plans for baseline eligibility
        and (p.vendor in 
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
        , 'Vade'
        , 'Valimail'
        , 'WatchGuard'
        , 'Zero Networks')
        or 
        (p.vendor ilike '%microsoft%' and ( 
        p.name ilike 'Cloud Contracts 365 - Go' 
        or p.name ilike '%FoxIT%'
        or p.name ilike '%ITagree%')
        )
        or
        (p.vendor = 'Sophos' and p.name not ilike '%CoC')
        )
        and round(1 - (r.wholesale_buy_rate / nullif(r.partner_buy_rate, 0)), 2) >= .25
),

-- Identify partners with special pricing on eligible products
-- Split into partner-specific and company-specific pricing for clearer logic
partner_specific_pricing as (
    select
        distinct rp.partner_id
        , p.id as product_id
    from cc.rate_plan rp
    inner join cc.product p on p.id = rp.product_id
    inner join eligible_products ep on ep.product_id = p.id
    where 
        rp.end_date is null 
        and rp.term not in ('Annual', '2 Year', '3 Year', 'Trial')
        and rp.partner_id is not null -- Partner-specific pricing
),

company_specific_pricing as (
    select
        distinct rp.company_id
        , p.id as product_id
    from cc.rate_plan rp
    inner join cc.product p on p.id = rp.product_id
    inner join eligible_products ep on ep.product_id = p.id
    where 
        rp.end_date is null 
        and rp.term not in ('Annual', '2 Year', '3 Year', 'Trial')
        and rp.company_id is not null -- Company-specific pricing
),

invoices as (
     -- Get invoices for eligible partners and products, excluding those with special pricing
     select
        fidbm.partner_key,
        fidbm.partner_uuid,
        dprt.partner_id,
        dprt.partner_name,
        fidbm.revenue_month,
        fidbm.invoice_uuid,
        fidbm.invoice_alternate_id,
        fidbm.invoice_row_uuid,
        fidbm.is_voided,
        fidbm.is_partner_invoice,
        fidbm.product_key,
        dp.product_id,
        fidbm.product_display_name,
        fidbm.subscription_uuid,
        fidbm.vendor_key,
        dv.vendor_key,
        dv.vendor_id,
        dv.vendor_name,
        fidbm.customer_key,
        dc.customer_id,
        fidbm.purchase_order_number,
        fidbm.invoice_business_unit_code,
        fidbm.row_type,
        fidbm.order_date,
        fidbm.service_start_date,
        fidbm.billing_period_start_date,
        fidbm.billing_period_end_date,
        fidbm.currency_code,
        fidbm.unit_of_measure,
        fidbm.billing_term,
        fidbm.charge_type,
        fidbm.bills_in_arrears,
        fidbm.invoice_date,
        fidbm.quantity,
        fidbm.pax8_cost_total,
        fidbm.partner_cost_total,
        fidbm.customer_cost_total,
        fidbm.customer_cost_total_after_tax,
        fidbm.customer_recurring_cost_total,
        fidbm.customer_recurring_cost_total_after_tax,
        fidbm.partner_cost_total * .25 as credit
    from dwh.fact_invoice_detail_by_month fidbm
    join dwh.dim_partner dprt on dprt.partner_key = fidbm.partner_key
    join dwh.dim_vendor dv on dv.vendor_key = fidbm.vendor_key
    join dwh.dim_product dp on dp.product_key = fidbm.product_key
    join dwh.dim_customer dc on dc.customer_key = fidbm.customer_key
    join attendees a on a.partner_uuid = dprt.partner_uuid
    join eligible_products ep on ep.product_id = dp.product_id -- ✅ Filter to eligible products
    where fidbm.invoice_date >= DATEADD(month, -24, GETDATE())
        and fidbm.partner_uuid not in ('a0e89840-665a-48f5-b6fb-1fd130a0a599')
        and billing_term not in ('Trial')
        and is_voided is FALSE
        and partner_cost_total > 0
        -- ✅ Exclude partners with special pricing for this specific product
        -- Check both partner-specific and company-specific pricing separately
        and not exists (
            select 1 
            from partner_specific_pricing psp 
            where psp.partner_id = dprt.partner_id
                and psp.product_id = dp.product_id
        )
        and not exists (
            select 1 
            from company_specific_pricing csp 
            where csp.company_id = dc.customer_id
                and csp.product_id = dp.product_id
        )
    order by 
        dprt.partner_name
        , dp.product_display_name
),

first_time_product_purchases AS (
    SELECT
        partner_id,
        vendor_id,
        MIN(invoice_date) AS first_purchase_date
    FROM
        invoices
    GROUP BY
        partner_id, vendor_id
    HAVING
        DATE_TRUNC('month', MIN(invoice_date)) = DATE '2025-07-01' -- Add in July, August, September
        -- order_date >= June 6
)

-- Final query: Partners eligible for Beyond 2025 discount program
-- Shows invoices for attendees who purchased eligible products for the first time
-- in July 2025, but ONLY for products where they don't have special pricing
SELECT
   distinct i.*
FROM
    invoices i
JOIN
    first_time_product_purchases f
    ON i.partner_id = f.partner_id
    AND i.vendor_id = f.vendor_id
    AND i.invoice_date = f.first_purchase_date
order by i.partner_name, i.product_display_name;