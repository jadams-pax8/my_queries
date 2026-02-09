WITH Dim_Currency AS (
SELECT *
FROM dwh.fact_currency_exchange_rate_by_day fcerbd
WHERE destination_iso_code = 'USD'
AND day = (
SELECT MAX(day)
FROM dwh.fact_currency_exchange_rate_by_day
WHERE destination_iso_code = 'USD'
)
),
current_partner AS ( -- only the row where is_current = TRUE
SELECT *
FROM dwh.dim_partner
WHERE is_current IS TRUE
AND partner_is_deleted IS NOT TRUE
AND partner_is_test IS NOT TRUE
),
latest_attr AS ( -- 1 row per partner_uuid
SELECT
dpa.partner_uuid,
MAX(CASE WHEN dpa.partner_attr_name = 'salesforce_account_id' THEN dpa.partner_attr_value END) AS salesforce_account_id
FROM dwh.dim_partner_attribute dpa
WHERE dpa.is_latest = TRUE -- already the "current" snapshot
GROUP BY dpa.partner_uuid
),
dim_partner AS (
SELECT
dp.partner_key AS all_partner_keys,
la.salesforce_account_id,
cp.partner_id,
dp.partner_uuid,
cp.partner_key as current_partner_key
FROM dwh.dim_partner dp -- all versions
JOIN current_partner cp
ON cp.partner_uuid = dp.partner_uuid -- keeps only partners that are "alive"
LEFT JOIN latest_attr la
ON la.partner_uuid = dp.partner_uuid
),
MQL_Bookings AS (
  SELECT
    fopm.partner_key,
    fopm.customer_key,
    fopm.product_key,
    fopm.order_provision_month,
    COUNT(fopm.order_id) AS order_id_count,
    fopm.vendor_key,
    SUM(fopm.pax8_gross_recurring_bookings) AS pax8_gross_recurring_bookings,
    SUM(fopm.pax8_net_recurring_bookings) AS pax8_net_recurring_bookings,
    ROUND(
      SUM(
        CAST(fopm.pax8_gross_recurring_bookings AS DECIMAL(38, 10)) * CAST(dc.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_gross_recurring_bookings_USD,
    ROUND(
      SUM(
        CAST(fopm.pax8_net_recurring_bookings AS DECIMAL(38, 10)) * CAST(dc.exchange_rate AS DECIMAL(38, 10))
      ), 2
    ) AS pax8_net_recurring_bookings_USD,
    dc.exchange_rate,
    cur.currency_api_code,
    dc.source_iso_code,
    dc.day AS exchange_rate_date
  FROM dwh.fact_order_provision_by_month fopm
  LEFT JOIN dwh.dim_employee demp
    ON fopm.employee_key_solution_consultant = demp.employee_key
  LEFT JOIN dwh.dim_partner par
    ON par.partner_key = fopm.partner_key
  LEFT JOIN dwh.dim_product prod
    ON prod.product_key = fopm.product_key
  LEFT JOIN dwh.dim_currency cur
    ON cur.currency_key = fopm.currency_key
  LEFT JOIN dwh.dim_customer dc_cust
    ON dc_cust.customer_key = fopm.customer_key
  LEFT JOIN dwh.dim_vendor ven
    ON ven.vendor_key = fopm.vendor_key
  LEFT JOIN Dim_Currency dc
    ON dc.source_iso_code = cur.currency_api_code
  WHERE fopm.order_provision_month >= DATEADD(MONTH, -12, CURRENT_DATE)
    AND fopm.order_line_item_is_voided IS NOT TRUE
    AND NOT par.partner_is_test
    AND NOT par.partner_is_deleted
    AND NOT prod.product_is_custom
    AND NOT prod.product_is_deleted
  GROUP BY
    fopm.partner_key,
    fopm.customer_key,
    fopm.product_key,
    fopm.order_provision_month,
    fopm.vendor_key,
    cur.currency_api_code,
    dc.exchange_rate,
    dc.source_iso_code,
    dc.day
)
SELECT
mql.*,
dp.current_partner_key,
  SUM(mql.pax8_gross_recurring_bookings_USD) OVER (
    PARTITION BY dp.current_partner_key, mql.order_provision_month
  ) AS partner_total_gross_bookings_usd_by_month,
  SUM(mql.pax8_net_recurring_bookings_USD) OVER (
    PARTITION BY dp.current_partner_key, mql.order_provision_month
  ) AS partner_total_net_bookings_usd_by_month
FROM MQL_Bookings mql
LEFT JOIN dim_partner dp
  ON dp.all_partner_keys = mql.partner_key
where dp.current_partner_key in ('a04972df0ea16faff472b3bd47028ee3','0128c0e185e7ae99597099a6f7c86ef4','b778892b0cfa2264afd47ad1c20de119','9bf9e6ac70d75251a73c3074a761fd77');