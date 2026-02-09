
WITH
  approved_leads AS (
    SELECT DISTINCT
      pm.leadid,
      l.full_salesforce_id_a__c,
      pm.membershipdate AS approved_membership_date
    FROM
      marketo.program_members pm
      LEFT JOIN marketo.leads l ON pm.leadid = l.id
    WHERE
      pm.program = 'PS-2025-Partner Signup-GLBL-3294'
      AND pm.statusname = 'Approved'
      AND l.full_salesforce_id_a__c IS NOT NULL
  ),
  selected_partners AS (
    SELECT
      par.partner_key,
      MIN(al.approved_membership_date) AS approved_membership_date
    FROM
      approved_leads al
      JOIN (
        SELECT DISTINCT
          dp.partner_key,
          att.partner_attr_value AS salesforce_account_id
        FROM
          dwh.dim_partner dp
          JOIN dwh.dim_partner_attribute att ON dp.partner_uuid = att.partner_uuid
        WHERE
          partner_is_test = FALSE
          AND partner_is_deleted IS FALSE
          AND att.partner_attr_name = 'salesforce_account_id'
          AND att.partner_attr_value IS NOT NULL
      ) par ON par.salesforce_account_id = al.full_salesforce_id_a__c
    GROUP BY
      par.partner_key
  ),
  partners AS (
    SELECT
      *
    FROM
      (
        SELECT
          dp.partner_key,
          dp.partner_id,
          dp.partner_uuid,
          dp.partner_name,
          dp.partner_segment,
          dp.partner_potential_segment,
          dp.partner_industry,
          dp.partner_billing_country,
          dp.partner_revenue_tier_description AS voyager_tier,
          dp.partner_created_date,
          att.partner_attr_name,
          att.partner_attr_value
        FROM
          dwh.dim_partner dp
          JOIN dwh.dim_partner_attribute att ON dp.partner_uuid = att.partner_uuid
        WHERE
          partner_is_test = FALSE
          AND partner_is_deleted IS FALSE
      ) PIVOT (
        MAX(partner_attr_value) FOR partner_attr_name IN ('salesforce_account_id', 'salesforce_cam_user_id')
      )
  ),
  latest_currency AS (
    SELECT
      *
    FROM
      dwh.fact_currency_exchange_rate_by_day fcerbd
    WHERE
      destination_iso_code = 'USD'
      AND day = (
        SELECT
          MAX(day)
        FROM
          dwh.fact_currency_exchange_rate_by_day
        WHERE
          destination_iso_code = 'USD'
      )
  ),
  rev AS (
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
      -- Approval date
      sp.approved_membership_date,
      -- Order info
      fopme.order_uuid,
      fopme.order_id,
      fopme.order_line_item_id,
      fopme.order_line_item_uuid,
      fopme.subscription_id,
      fopme.order_provision_month::date,
      fopme.provision_start_date::date,
      fopme.provision_end_date::date,
      fopme.order_line_item_created_ts::date AS order_line_item_created_date,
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
      -- Metrics (Original Currency)
      COUNT(fopme.order_id) AS order_id_count,
      SUM(fopme.order_line_item_quantity) AS order_line_item_quantity,
      SUM(fopme.partner_gross_bookings) AS partner_gross_bookings,
      SUM(fopme.partner_gross_recurring_bookings) AS partner_gross_recurring_bookings,
      SUM(fopme.partner_net_bookings) AS partner_net_bookings,
      SUM(fopme.partner_net_recurring_bookings) AS partner_net_recurring_bookings,
      SUM(fopme.exp_partner_net_recurring_bookings) AS exp_partner_net_recurring_bookings,
      SUM(
        fopme.exp_partner_net_recurring_bookings_no_modifier
      ) AS exp_partner_net_recurring_bookings_no_modifier,
      SUM(fopme.pax8_gross_bookings) AS pax8_gross_bookings,
      SUM(fopme.pax8_gross_recurring_bookings) AS pax8_gross_recurring_bookings,
      SUM(fopme.pax8_net_bookings) AS pax8_net_bookings,
      SUM(fopme.pax8_net_recurring_bookings) AS pax8_net_recurring_bookings,
      SUM(fopme.exp_pax8_net_recurring_bookings) AS exp_pax8_net_recurring_bookings,
      SUM(fopme.exp_pax8_net_recurring_bookings_no_modifier) AS exp_pax8_net_recurring_bookings_no_modifier,
      -- Metrics (Converted to USD)
      ROUND(
        SUM(
          CAST(COALESCE(fopme.pax8_gross_bookings, 0) AS DECIMAL(38, 10)) * 
          CASE 
            WHEN c.currency_api_code = 'USD' OR c.currency_api_code IS NULL THEN 1.0
            ELSE COALESCE(CAST(cur.exchange_rate AS DECIMAL(38, 10)), 1.0)
          END
        ), 2
      ) AS pax8_gross_bookings_USD,
      ROUND(
        SUM(
          CAST(COALESCE(fopme.pax8_net_bookings, 0) AS DECIMAL(38, 10)) * 
          CASE 
            WHEN c.currency_api_code = 'USD' OR c.currency_api_code IS NULL THEN 1.0
            ELSE COALESCE(CAST(cur.exchange_rate AS DECIMAL(38, 10)), 1.0)
          END
        ), 2
      ) AS pax8_net_bookings_USD,
      ROUND(
        SUM(
          CAST(COALESCE(fopme.pax8_gross_recurring_bookings, 0) AS DECIMAL(38, 10)) * 
          CASE 
            WHEN c.currency_api_code = 'USD' OR c.currency_api_code IS NULL THEN 1.0
            ELSE COALESCE(CAST(cur.exchange_rate AS DECIMAL(38, 10)), 1.0)
          END
        ), 2
      ) AS pax8_gross_recurring_bookings_USD,
      ROUND(
        SUM(
          CAST(COALESCE(fopme.pax8_net_recurring_bookings, 0) AS DECIMAL(38, 10)) * 
          CASE 
            WHEN c.currency_api_code = 'USD' OR c.currency_api_code IS NULL THEN 1.0
            ELSE COALESCE(CAST(cur.exchange_rate AS DECIMAL(38, 10)), 1.0)
          END
        ), 2
      ) AS pax8_net_recurring_bookings_USD
    FROM
      mart_sales.fact_order_provision_by_month_Exp fopme
      LEFT JOIN dwh.dim_employee demp ON fopme.employee_key_solution_consultant = demp.employee_key
      JOIN partners par ON par.partner_key = fopme.partner_key
      JOIN selected_partners sp ON par.partner_key = sp.partner_key
      LEFT JOIN dwh.dim_product prod ON prod.product_key = fopme.product_key
      LEFT JOIN dwh.dim_currency c ON c.currency_key = fopme.currency_key
      LEFT JOIN latest_currency cur ON cur.source_iso_code = c.currency_api_code
      LEFT JOIN dwh.dim_customer dc ON dc.customer_key = fopme.customer_key
      LEFT JOIN dwh.dim_vendor ven ON ven.vendor_key = fopme.vendor_key
    WHERE
      fopme.order_line_item_is_voided IS NOT TRUE
      AND NOT prod.product_is_custom
      AND NOT prod.product_is_deleted
      -- Only include transactions on or after the approval membership date
      AND fopme.order_line_item_created_ts::date >= sp.approved_membership_date
    GROUP BY
      par.partner_key,
      par.partner_uuid,
      par.partner_id,
      par.salesforce_account_id,
      par.partner_name,
      par.partner_billing_country,
      par.voyager_tier,
      par.partner_segment,
      sp.approved_membership_date,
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
      cur.exchange_rate,
      c.currency_api_code
  ),
  -- Rank transactions to get first transaction per partner
  ranked_rev AS (
    SELECT
      *,
      ROW_NUMBER() OVER (
        PARTITION BY
          partner_key
        ORDER BY
          order_line_item_created_date ASC,
          provision_start_date ASC,
          order_id ASC,
          order_line_item_id ASC
      ) AS transaction_rank
    FROM
      rev
  ),
  -- Calculate total pax8_net_recurring_bookings per partner (all transactions) in USD
  partner_totals AS (
    SELECT
      partner_key,
      SUM(
        COALESCE(pax8_net_recurring_bookings, 0) * 
        CASE 
          WHEN source_iso_code = 'USD' OR source_iso_code IS NULL THEN 1.0
          ELSE COALESCE(exchange_rate::numeric, 1.0)
        END
      ) AS total_pax8_net_recurring_bookings
    FROM
      rev
    GROUP BY
      partner_key
  )
SELECT
  rr.*
FROM
  ranked_rev rr
ORDER BY
  rr.partner_key,
  rr.order_line_item_created_date ASC,
  rr.provision_start_date ASC,
  rr.order_id ASC,
  rr.order_line_item_id ASC
LIMIT
  300000;