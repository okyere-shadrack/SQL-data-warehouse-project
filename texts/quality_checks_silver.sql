/* ============================================================================
 SCRIPT PURPOSE:
 This script performs quality checks on the Silver layer tables after the
 load_silver procedure has completed. The checks validate that the
 transformations applied in the Silver layer produced clean, consistent,
 and trustworthy data before it is consumed by the Gold layer.

 Each check targets a specific data quality dimension:
   1. Uniqueness      - no duplicate primary keys in dimension tables
   2. Completeness    - required fields are not null
   3. Validity        - coded values match the expected standardized domain
   4. Consistency     - derived/calculated values are internally consistent
   5. Referential     - foreign keys exist in their parent dimension
   6. Timeliness      - dates fall within plausible ranges (no future dates)

 Results are returned as a single result set with a check name, status
 (PASS/FAIL), and the count of offending rows. A PASS means zero issues.
 ============================================================================
*/

/* ----------------------------------------------------------------------------
 CHECK 1: UNIQUENESS - crm_cust_info.cst_id should be unique
 The Silver load deduplicates by cst_id; any duplicate here means the
 ROW_NUMBER() logic failed or the source contains unexpected duplicates.
 ----------------------------------------------------------------------------
*/
SELECT
    'crm_cust_info: duplicate cst_id' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT cst_id
    FROM silver.crm_cust_info
    GROUP BY cst_id
    HAVING COUNT(*) > 1
) d;

/* ----------------------------------------------------------------------------
 CHECK 2: UNIQUENESS - crm_prd_info.prd_id should be unique
 ----------------------------------------------------------------------------
*/
SELECT
    'crm_prd_info: duplicate prd_id' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT prd_id
    FROM silver.crm_prd_info
    GROUP BY prd_id
    HAVING COUNT(*) > 1
) d;

/* ----------------------------------------------------------------------------
 CHECK 3: COMPLETENESS - crm_cust_info required fields not null
 cst_id, cst_key, firstname, lastname, gender, marital status must be present
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_cust_info: null required fields' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_cust_info
WHERE cst_id IS NULL
   OR cst_key IS NULL
   OR cst_firstname IS NULL
   OR cst_lastname IS NULL
   OR cst_gndr IS NULL
   OR cst_marital_status IS NULL;

/* ----------------------------------------------------------------------------
 CHECK 4: VALIDITY - crm_cust_info coded values match standardized domain
 Gender should only be Male/Female/n/a; marital status Married/Single/n/a
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_cust_info: invalid gender values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_cust_info
WHERE cst_gndr NOT IN ('Male', 'Female', 'n/a');

SELECT
    'crm_cust_info: invalid marital status values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_cust_info
WHERE cst_marital_status NOT IN ('Married', 'Single', 'n/a');

 /*----------------------------------------------------------------------------
 CHECK 5: CLEANSING - crm_cust_info names must have no leading/trailing spaces
 TRIM() should have removed all surrounding whitespace.
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_cust_info: untrimmed names' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_cust_info
WHERE cst_firstname <> TRIM(cst_firstname)
   OR cst_lastname  <> TRIM(cst_lastname);

/* ----------------------------------------------------------------------------
 CHECK 6: VALIDITY - crm_prd_info product line mapped to expected domain
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_prd_info: invalid prd_line values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_prd_info
WHERE prd_line NOT IN ('Mountain', 'Road', 'Other Sales', 'Touring', 'n/a');

/* ----------------------------------------------------------------------------
 CHECK 7: CONSISTENCY - crm_prd_info validity window is logical
 prd_end_dt must be >= prd_start_dt (or NULL for the current open record).
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_prd_info: end date before start date' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_prd_info
WHERE prd_end_dt IS NOT NULL
  AND prd_end_dt < prd_start_dt;

/* ----------------------------------------------------------------------------
 CHECK 8: CONSISTENCY - crm_sales_details revenue equation holds
 Silver recalculates so sls_sales = sls_quantity * sls_price. Any row
 where this fails indicates the recalculation logic did not apply.
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_sales_details: sales != quantity * price' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_sales_details
WHERE sls_sales <> sls_quantity * sls_price;

/* ----------------------------------------------------------------------------
 CHECK 9: VALIDITY - crm_sales_details date ordering is logical
 Order date should not be after ship date, and ship date not after due date.
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_sales_details: order date after ship date' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_sales_details
WHERE sls_order_dt > sls_ship_dt;

SELECT
    'crm_sales_details: ship date after due date' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_sales_details
WHERE sls_ship_dt > sls_due_dt;

/* ----------------------------------------------------------------------------
 CHECK 10: VALIDITY - crm_sales_details no null primary keys
 sls_ord_num and sls_prd_key are required to link the sale to order/product.
 ----------------------------------------------------------------------------
 */
SELECT
    'crm_sales_details: null order or product key' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_sales_details
WHERE sls_ord_num IS NULL
   OR sls_prd_key IS NULL;

/* ----------------------------------------------------------------------------
 CHECK 11: CLEANSING - erp_cust_az12 cid must not have the 'NAS' prefix
 The load strips 'NAS' so cid aligns with CRM cst_key.
 ----------------------------------------------------------------------------
 */
SELECT
    'erp_cust_az12: cid still has NAS prefix' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_cust_az12
WHERE cid LIKE 'NAS%';

/* ----------------------------------------------------------------------------
 CHECK 12: VALIDITY - erp_cust_az12 birthdate not in the future
 Future birthdates are set to NULL during load; any non-null future date
 means the check did not run.
 ----------------------------------------------------------------------------
 */
SELECT
    'erp_cust_az12: future birthdate' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_cust_az12
WHERE bdate > GETDATE();

/* ----------------------------------------------------------------------------
 CHECK 13: VALIDITY - erp_cust_az12 gender standardized domain
 ----------------------------------------------------------------------------
*/
SELECT
    'erp_cust_az12: invalid gen values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_cust_az12
WHERE gen NOT IN ('Male', 'Female', 'n/a');

/* ----------------------------------------------------------------------------
 CHECK 14: CLEANSING - erp_loc_a101 cid must not contain hyphens
 Hyphens are removed during load to align with CRM cst_key.
 ----------------------------------------------------------------------------
*/
SELECT
    'erp_loc_a101: cid still contains hyphen' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_loc_a101
WHERE cid LIKE '%-%';

/* ----------------------------------------------------------------------------
 CHECK 15: VALIDITY - erp_loc_a101 country mapped to expected domain
 Standardized countries should be readable names or 'n/a'.
 ----------------------------------------------------------------------------
*/
SELECT
    'erp_loc_a101: unmapped country code' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_loc_a101
WHERE cntry IN ('DE', 'US', 'USA');

/* ----------------------------------------------------------------------------
 CHECK 16: CLEANSING - erp_px_cat_g1v2 fields must be trimmed
 ----------------------------------------------------------------------------
*/
SELECT
    'erp_px_cat_g1v2: untrimmed category fields' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_px_cat_g1v2
WHERE cat <> TRIM(cat)
   OR subcat <> TRIM(subcat)
   OR maintenance <> TRIM(maintenance);

/* ----------------------------------------------------------------------------
 CHECK 17: REFERENTIAL - crm_sales_details.cust_id exists in crm_cust_info
 Sales records must link to a valid customer in the Silver customer dimension.
 ----------------------------------------------------------------------------
*/
SELECT
    'crm_sales_details: orphan cust_id' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_sales_details s
LEFT JOIN silver.crm_cust_info c
       ON s.sls_cust_id = c.cst_id
WHERE c.cst_id IS NULL;

/* ----------------------------------------------------------------------------
 CHECK 18: REFERENTIAL - crm_sales_details.prd_key exists in crm_prd_info
 Note: prd_key is the stripped key; join on the Silver product key.
 ----------------------------------------------------------------------------
*/
SELECT
    'crm_sales_details: orphan prd_key' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.crm_sales_details s
LEFT JOIN silver.crm_prd_info p
       ON s.sls_prd_key = p.prd_key
WHERE p.prd_key IS NULL;

/* ----------------------------------------------------------------------------
 CHECK 19: INTEGRATION - erp_cust_az12.cid aligns with crm_cust_info.cst_key
 Verifies cross-system customer keys can be joined for Gold layer.
 ----------------------------------------------------------------------------
*/
SELECT
    'erp_cust_az12: cid not in crm_cust_info' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM silver.erp_cust_az12 e
LEFT JOIN silver.crm_cust_info c
       ON e.cid = c.cst_key
WHERE c.cst_key IS NULL;

/* ----------------------------------------------------------------------------
 CHECK 20: ROW COUNTS - compare Bronze vs Silver to detect lost records
 Silver should have <= Bronze rows due to deduplication/filtering.
 ----------------------------------------------------------------------------
*/
SELECT
    'crm_cust_info' AS table_name,
    (SELECT COUNT(*) FROM bronze.crm_cust_info) AS bronze_rows,
    (SELECT COUNT(*) FROM silver.crm_cust_info) AS silver_rows
UNION ALL
SELECT 'crm_prd_info',
    (SELECT COUNT(*) FROM bronze.crm_prd_info),
    (SELECT COUNT(*) FROM silver.crm_prd_info)
UNION ALL
SELECT 'crm_sales_details',
    (SELECT COUNT(*) FROM bronze.crm_sales_details),
    (SELECT COUNT(*) FROM silver.crm_sales_details)
UNION ALL
SELECT 'erp_cust_az12',
    (SELECT COUNT(*) FROM bronze.erp_cust_az12),
    (SELECT COUNT(*) FROM silver.erp_cust_az12)
UNION ALL
SELECT 'erp_loc_a101',
    (SELECT COUNT(*) FROM bronze.erp_loc_a101),
    (SELECT COUNT(*) FROM silver.erp_loc_a101)
UNION ALL
SELECT 'erp_px_cat_g1v2',
    (SELECT COUNT(*) FROM bronze.erp_px_cat_g1v2),
    (SELECT COUNT(*) FROM silver.erp_px_cat_g1v2);
