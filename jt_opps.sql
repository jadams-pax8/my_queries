WITH AllOpps AS (
    --AllOpps pulls all vendor-opportunity records (currently not filtering on isclosed/iswon)
    SELECT
        o.createddate::date AS opp_created_date,
        o.id AS opportunity_id,
        o.isclosed,
        o.iswon,
        o.closedate::date AS opp_close_date,
        o.id AS oppty_id,
        o.accountid,
        o.recordtypeid,
        o.name,
        o.category__c,
        o.subcategory__c,
        o.vendor_opportunity__c,
        o.stagename,
        o.vendor_lookup__c,
        o.amount,
        o.account_billing_country__c,
        o.opportunity_category__c,
        o.nmrr__c AS projected_nmrr,
        o.full_salesforce_id_o__c,
        o.ownerid,
        o.account_owner__c
    FROM sf.opportunity o
    WHERE
        o.recordtypeid IN ('0122L000000eWTVQA2') --Vendor Opps only
        -- (Note: we are not filtering here for isclosed=TRUE, iswon=TRUE
        --  because we still want to see the row, just with those 7 columns as NULL.)
),
SF_Vendors AS (
    SELECT
        id,
        CASE
            WHEN LOWER("name")='microsoft modern workplace, powerapps, business application, security and business continuity' THEN 'Microsoft'
            WHEN LOWER("name")='amazon web services' THEN 'AWS'
            WHEN LOWER("name")='bam boom cloud' THEN 'bam boom cloud, a pax8 company'
            WHEN LOWER("name")='domotz inc.' THEN 'domotz'
            WHEN LOWER("name")='microsoft azure and infrastructure' THEN 'microsoft azure'
            WHEN LOWER("name")='mspbots.ai' THEN 'mspbots'
            WHEN LOWER("name")='mspcfo llc' THEN 'mspcfo'
            WHEN LOWER("name")='trend micro' THEN 'trendmicro'
            WHEN LOWER("name")='airslate inc.' THEN 'airslate'
            WHEN LOWER("name")='superops ai' THEN 'superops'
            WHEN LOWER("name")='symantec corp' THEN 'symantec'
            WHEN LOWER("name")='valimail inc.' THEN 'valimail'
            WHEN LOWER("name")='watchguard technologies' THEN 'watchguard'
            WHEN LOWER("name")='webroot inc.' THEN 'webroot'
            WHEN LOWER("name")='skykick cloud manager basic' THEN 'SkyKick'
            ELSE "name"
        END AS vendor_or_product_name,
        record_type_name__c AS account_type
    FROM sf.account
    WHERE "__deleted" IS NOT TRUE
),
PartnerData AS (
    --(Same logic as before)
    SELECT
        dp.partner_sf_account_id,
        dp.partner_name,
        dp.partner_external_segment AS enlyft_segment,
        dp.partner_account_segmentation
    FROM esdw.dim_partner dp
    WHERE dp.is_current=TRUE
),
AllRows AS (
    -- AllRows is our big subselect; we keep everything so we can apply final logic outside
    SELECT DISTINCT
        ao.opp_created_date,
        ao.stagename,
        ao.opportunity_id,
        ao.isclosed,
        ao.iswon,
        ao.name as opp_name,
        ao.opp_close_date,
        ao.ownerid AS cam_id,
        ao.account_owner__c AS cam_name,
        ao.accountid AS partner_sf_account_id,
        pd.partner_name,
        pd.enlyft_segment,
        pd.partner_account_segmentation,
        ao.account_billing_country__c AS country,
        CASE
            WHEN ao.recordtypeid = '0122L000000eWTVQA2' THEN 'Vendor Opp'
            WHEN ao.recordtypeid = '0122L000000F42oQAC' THEN 'Sub Deal'
        END AS opp_type,
        ao.accountid AS sf_account_id,
        ao.category__c,
        ao.subcategory__c,
        -- Keep the raw columns but do NOT mask them here
        va.vendor_or_product_name,
        ao.amount AS product_projected_amount,
        ao.projected_nmrr AS opp_projected_nmrr
    FROM AllOpps ao
    LEFT JOIN sf.opportunitycontactrole ocr
        ON ao.oppty_id = ocr.opportunityid
    LEFT JOIN SF_Vendors va
        ON ao.vendor_lookup__c = va.id
    LEFT JOIN PartnerData pd
        ON ao.accountid = pd.partner_sf_account_id
)
SELECT
    AllRows.opp_created_date,
    AllRows.stagename,
    AllRows.opportunity_id,
    AllRows.isclosed,
    AllRows.iswon,
    AllRows.opp_name,
    AllRows.opp_close_date,
    AllRows.partner_name,
    AllRows.partner_sf_account_id,
    AllRows.enlyft_segment,
    AllRows.partner_account_segmentation,
    AllRows.country,
    AllRows.opp_type,
    AllRows.category__c,
    AllRows.subcategory__c,
    -- Always show vendor or product name (renamed as opp_vendor_or_product_name)
    COALESCE(AllRows.vendor_or_product_name, 'N/A') AS opp_vendor_or_product_name,
    -- Always show vendor name (defaulting to 'N/A' if null)
    COALESCE(AllRows.opp_projected_nmrr, 0) AS final_opp_projected_nmrr
FROM AllRows
ORDER BY
    AllRows.opp_created_date DESC,
    AllRows.partner_name
Limit 100