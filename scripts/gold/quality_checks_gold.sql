/* ============================================================================
 GOLD LAYER QUALITY CHECKS
 ============================================================================
 PURPOSE:
 Validates the Gold layer star schema after the views are created and
 refreshed from Silver. Checks cover star-schema integrity, referential
 integrity, measure consistency, domain validity, enrichment completeness,
 and source alignment.

 Each check returns check_name, status (PASS/FAIL/WARN), and offending_rows.
 FAIL must be resolved before publishing to reports; WARN indicates
 source-data gaps to review.
 ============================================================================
*/

-- ----------------------------------------------------------------------------
-- 1. DIMENSION UNIQUENESS - dim_customers.customer_key must be unique
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: duplicate customer_key' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT customer_key FROM gold.dim_customers
    GROUP BY customer_key HAVING COUNT(*) > 1
) d;

-- ----------------------------------------------------------------------------
-- 2. DIMENSION UNIQUENESS - dim_customers.customer_id must be unique
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: duplicate customer_id' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT customer_id FROM gold.dim_customers
    GROUP BY customer_id HAVING COUNT(*) > 1
) d;

-- ----------------------------------------------------------------------------
-- 3. DIMENSION UNIQUENESS - dim_products.product_key must be unique
-- ----------------------------------------------------------------------------
SELECT
    'dim_products: duplicate product_key' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT product_key FROM gold.dim_products
    GROUP BY product_key HAVING COUNT(*) > 1
) d;

-- ----------------------------------------------------------------------------
-- 4. DIMENSION UNIQUENESS - dim_products.product_id must be unique
-- ----------------------------------------------------------------------------
SELECT
    'dim_products: duplicate product_id' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT product_id FROM gold.dim_products
    GROUP BY product_id HAVING COUNT(*) > 1
) d;

-- ----------------------------------------------------------------------------
-- 5. COMPLETENESS - dim_customers required fields not null
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: null required fields' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE customer_key IS NULL
   OR customer_id IS NULL
   OR customer_number IS NULL
   OR first_name IS NULL
   OR last_name IS NULL;

-- ----------------------------------------------------------------------------
-- 6. COMPLETENESS - dim_products required fields not null
-- ----------------------------------------------------------------------------
SELECT
    'dim_products: null required fields' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_products
WHERE product_key IS NULL
   OR product_id IS NULL
   OR product_number IS NULL
   OR product_name IS NULL;

-- ----------------------------------------------------------------------------
-- 7. VALIDITY - dim_customers gender in standardized domain
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: invalid gender values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE gender NOT IN ('Male', 'Female', 'n/a');

-- ----------------------------------------------------------------------------
-- 8. VALIDITY - dim_customers marital_status in standardized domain
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: invalid marital_status values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE marital_status NOT IN ('Married', 'Single', 'n/a');

-- ----------------------------------------------------------------------------
-- 9. VALIDITY - dim_products product_line in standardized domain
-- ----------------------------------------------------------------------------
SELECT
    'dim_products: invalid product_line values' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_products
WHERE product_line NOT IN ('Mountain', 'Road', 'Other Sales', 'Touring', 'n/a');

-- ----------------------------------------------------------------------------
-- 10. CLEANSING - dim_customers names must be trimmed
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: untrimmed names' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE first_name <> TRIM(first_name)
   OR last_name  <> TRIM(last_name);

-- ----------------------------------------------------------------------------
-- 11. VALIDITY - dim_customers birthdate not in the future
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: future birthdate' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE birthdate > GETDATE();

-- ----------------------------------------------------------------------------
-- 12. REFERENTIAL - fact_sales.product_key resolves to dim_products
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: null product_key' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.fact_sales
WHERE product_key IS NULL;

-- ----------------------------------------------------------------------------
-- 13. REFERENTIAL - fact_sales.customer_key resolves to dim_customers
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: null customer_key' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.fact_sales
WHERE customer_key IS NULL;

-- ----------------------------------------------------------------------------
-- 14. CONSISTENCY - fact_sales.sales_amount = quantity * price
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: sales_amount != quantity * price' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.fact_sales
WHERE sales_amount <> quantity * price;

-- ----------------------------------------------------------------------------
-- 15. DATE LOGIC - order_date must not be after ship_date
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: order_date > ship_date' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.fact_sales
WHERE order_date > ship_date;

-- ----------------------------------------------------------------------------
-- 16. DATE LOGIC - ship_date must not be after due_date
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: ship_date > due_date' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.fact_sales
WHERE ship_date > due_date;

-- ----------------------------------------------------------------------------
-- 17. COMPLETENESS - fact_sales quantity and price are positive
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: non-positive quantity or price' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM gold.fact_sales
WHERE quantity <= 0 OR price < 0;

-- ----------------------------------------------------------------------------
-- 18. ENRICHMENT - dim_customers gender 'n/a' rate
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: gender is n/a' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'WARN' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE gender = 'n/a';

-- ----------------------------------------------------------------------------
-- 19. ENRICHMENT - dim_customers country 'n/a' rate
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: country is n/a' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'WARN' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_customers
WHERE country = 'n/a';

-- ----------------------------------------------------------------------------
-- 20. ENRICHMENT - dim_products category 'n/a' rate
-- ----------------------------------------------------------------------------
SELECT
    'dim_products: category is n/a' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'WARN' END AS status,
    COUNT(*) AS offending_rows
FROM gold.dim_products
WHERE category = 'n/a';

-- ----------------------------------------------------------------------------
-- 21. SOURCE ALIGNMENT - dim_customers row count matches Silver master
-- ----------------------------------------------------------------------------
SELECT
    'dim_customers: row count vs silver' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT
        (SELECT COUNT(*) FROM gold.dim_customers)   AS gold_rows,
        (SELECT COUNT(*) FROM silver.crm_cust_info) AS silver_rows
) r
WHERE gold_rows <> silver_rows;

-- ----------------------------------------------------------------------------
-- 22. SOURCE ALIGNMENT - dim_products row count matches active Silver rows
-- ----------------------------------------------------------------------------
SELECT
    'dim_products: row count vs silver active' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT
        (SELECT COUNT(*) FROM gold.dim_products) AS gold_rows,
        (SELECT COUNT(*) FROM silver.crm_prd_info WHERE prd_end_dt IS NULL) AS silver_rows
) r
WHERE gold_rows <> silver_rows;

-- ----------------------------------------------------------------------------
-- 23. SOURCE ALIGNMENT - fact_sales row count matches Silver sales
-- ----------------------------------------------------------------------------
SELECT
    'fact_sales: row count vs silver' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS offending_rows
FROM (
    SELECT
        (SELECT COUNT(*) FROM gold.fact_sales)          AS gold_rows,
        (SELECT COUNT(*) FROM silver.crm_sales_details) AS silver_rows
) r
WHERE gold_rows <> silver_rows;

-- ----------------------------------------------------------------------------
-- 24. SUMMARY - row counts across Gold objects and Silver sources
-- ----------------------------------------------------------------------------
SELECT 'dim_customers' AS object_name,
       (SELECT COUNT(*) FROM gold.dim_customers)   AS gold_rows,
       (SELECT COUNT(*) FROM silver.crm_cust_info) AS silver_rows
UNION ALL
SELECT 'dim_products',
       (SELECT COUNT(*) FROM gold.dim_products),
       (SELECT COUNT(*) FROM silver.crm_prd_info WHERE prd_end_dt IS NULL)
UNION ALL
SELECT 'fact_sales',
       (SELECT COUNT(*) FROM gold.fact_sales),
       (SELECT COUNT(*) FROM silver.crm_sales_details);
