SELECT
    ocr.opportunityid,
    ocr.contactid,
    ocr.role,
    ocr.createddate
FROM  sf.opportunitycontactrole ocr 
LIMIT 1000;