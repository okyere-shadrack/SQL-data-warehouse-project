

/* ============================================================================
 GOLD LAYER VIEWS
 ============================================================================
 PURPOSE:
 The Gold layer is the business-ready, consumption layer of the data
 warehouse. It exposes a star schema (dimensions + fact) built entirely
 from the Silver layer (cleansed, deduplicated, standardized data).

 USAGE:
 Analysts and BI tools query these views directly for reporting, dashboards,
 and ad-hoc analysis. Surrogate keys decouple the warehouse from source
 system keys, so downstream reports stay stable when source keys change.
 All views are rebuilt on each Gold load (full refresh).
 ============================================================================
*/

/* ----------------------------------------------------------------------------
 VIEW: gold.dim_customers
 PURPOSE:
   Unified customer dimension combining CRM customer master with ERP
   demographics (birthdate, gender) and ERP location (country).
   CRM is the system of record for name, marital status, and gender;
   ERP fills gender when CRM gender is 'n/a'.
 USAGE:
   Join to gold.fact_sales on customer_key. Use customer_number to link
   back to ERP source records.
 NOTES:
   customer_key is generated via ROW_NUMBER() and is NON-DETERMINISTIC
   across reloads. If referential stability is required, materialize this
   as a table with an IDENTITY column instead.
 ----------------------------------------------------------------------------
*/
CREATE OR ALTER VIEW gold.dim_customers
AS
SELECT
    ROW_NUMBER() OVER (ORDER BY ci.cst_id) AS customer_key,
    ci.cst_id                              AS customer_id,
    ci.cst_key                             AS customer_number,
    ci.cst_firstname                       AS first_name,
    ci.cst_lastname                        AS last_name,
    COALESCE(la.cntry, 'n/a')              AS country,
    ci.cst_marital_status                  AS marital_status,
    CASE
        WHEN ci.cst_gndr <> 'n/a' THEN ci.cst_gndr   -- CRM is master for gender
        ELSE COALESCE(ca.gen, 'n/a')
    END                                    AS gender,
    ca.bdate                               AS birthdate,
    ci.cst_create_date                     AS create_date
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
       ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
       ON ci.cst_key = la.cid;
GO


/* ----------------------------------------------------------------------------
 VIEW: gold.dim_products
 PURPOSE:
   Product dimension containing only currently active products
   (prd_end_dt IS NULL). Enriched with ERP category hierarchy.
 USAGE:
   Join to gold.fact_sales on product_key. Filter by category,
   subcategory, or product_line for product analytics.
 NOTES:
   The WHERE prd_end_dt IS NULL filter excludes historical/expired
   product versions. If you need full product history, query
   silver.crm_prd_info directly.
 ----------------------------------------------------------------------------
*/ 

CREATE OR ALTER VIEW gold.dim_products
AS
SELECT
    ROW_NUMBER() OVER (ORDER BY p.prd_start_dt, p.prd_key) AS product_key,
    p.prd_id  AS product_id,
    p.prd_key AS product_number,
    p.prd_nm AS product_name,
    p.cat_id AS category_id,
    COALESCE(c.cat, 'n/a') AS category,
    COALESCE(c.subcat, 'n/a') AS subcategory,
    COALESCE(c.maintenance, 'n/a')  AS maintenance,
    p.prd_cost      AS cost,
    p.prd_line      AS product_line,
    p.prd_start_dt  AS start_date
FROM silver.crm_prd_info p
LEFT JOIN silver.erp_px_cat_g1v2 c
       ON p.cat_id = c.id
WHERE p.prd_end_dt IS NULL;
GO


/* ----------------------------------------------------------------------------
 VIEW: gold.fact_sales
 PURPOSE:
   Sales fact table at order-line grain. Measures (sales_amount, quantity,
   price) are linked to customer and product dimensions via surrogate keys.
 USAGE:
   Primary table for revenue, quantity, and pricing analysis. Join to
   gold.dim_customers and gold.dim_products on customer_key / product_key
   to slice sales by customer or product attributes.
 NOTES:
   LEFT JOINs preserve all sales rows. product_key or customer_key may be
   NULL if a sales line has no matching dimension record (orphan row);
   monitor these with the Gold integration checks.
 ----------------------------------------------------------------------------
*/
CREATE OR ALTER VIEW gold.fact_sales 
AS
SELECT
    sd.sls_ord_num AS order_number,
    pr.product_key, 
    cu.customer_key,
    sd.sls_order_dt AS order_date,
    sd.sls_ship_dt AS ship_date,
    sd.sls_due_dt AS due_date,
    sd.sls_sales AS sales_amount,
    sd.sls_quantity AS quantity,
    sd.sls_price AS price
FROM silver.crm_sales_details sd
LEFT JOIN gold.dim_products pr
       ON sd.sls_prd_key = pr.product_number
LEFT JOIN gold.dim_customers cu
       ON sd.sls_cust_id = cu.customer_id;
GO
