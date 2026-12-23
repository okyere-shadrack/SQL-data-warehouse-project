# Data Dictionary for Gold Layer

## Overview

The Gold layer is the **business-ready, consumption layer** of the data warehouse. It is modeled as a **star schema** consisting of two dimension views (`gold.dim_customers`, `gold.dim_products`) and one fact table/view (`gold.fact_sales`). It is built entirely from the Silver layer, which provides cleansed, deduplicated, and standardized data.

**Purpose:** Provide analysts and BI tools with a simple, query-optimized schema for customer, product, and sales analytics. Surrogate keys decouple the warehouse from source system keys, and dimensions are denormalized across CRM and ERP sources.

**Refresh strategy:** Full refresh — dimensions and fact are rebuilt from Silver on each load.

### Object Summary

| Object | Type | Grain | Primary Sources | Consumers |
|---|---|---|---|---|
| `gold.dim_customers` | Dimension | One row per customer | `silver.crm_cust_info`, `silver.erp_cust_az12`, `silver.erp_loc_a101` | BI, reporting, segmentation |
| `gold.dim_products` |Dimension | One row per active product (`prd_end_dt IS NULL`) | `silver.crm_prd_info`, `silver.erp_px_cat_g1v2` | BI, product analytics |
| `gold.fact_sales` | Fact | One row per sales order line | `silver.crm_sales_details` + dimensions | Revenue, sales performance |

### Star Schema Relationships

| From | To | Join Condition | Cardinality |
|---|---|---|---|
| `gold.fact_sales.product_key` | `gold.dim_products.product_key` | `=` | Many-to-one |
| `gold.fact_sales.customer_key` | `gold.dim_customers.customer_key` | `=` | Many-to-one |

---

## 1. `gold.dim_customers`

**Purpose:** Unified customer dimension combining CRM customer master with ERP demographics (birthdate, gender) and ERP location (country). CRM is the system of record for name, marital status, and gender; ERP fills gender when CRM is `n/a`.

| Column | Data Type | Nullable | Business Definition | Source / Derivation | Quality Rule |
|---|---|---|---|---|---|
| `customer_key` | INT | No | Surrogate key for customer dimension | `ROW_NUMBER() OVER (ORDER BY cst_id)` | Unique, not null |
| `customer_id` | INT | No | Natural customer ID from CRM | `silver.crm_cust_info.cst_id` | Unique, not null |
| `customer_number` | NVARCHAR(50) | No | Business customer key used to join ERP | `silver.crm_cust_info.cst_key` | Not null; matches ERP `cid` |
| `first_name` | NVARCHAR(50) | No | Customer first name | `silver.crm_cust_info.cst_firstname` | Not null; trimmed |
| `last_name` | NVARCHAR(50) | No | Customer last name | `silver.crm_cust_info.cst_lastname` | Not null; trimmed |
| `country` | NVARCHAR(50) | No | Customer country | `silver.erp_loc_a101.cntry`; `'n/a'` if missing | Domain: country or `n/a` |
| `marital_status` | NVARCHAR(50) | No | Marital status | `silver.crm_cust_info.cst_marital_status` | Domain: `Married`, `Single`, `n/a` |
| `gender` | NVARCHAR(50) | No | Customer gender | CRM `cst_gndr` if not `n/a`; else ERP `gen`; else `n/a` | Domain: `Male`, `Female`, `n/a` |
| `birthdate` | DATE | Yes | Date of birth | `silver.erp_cust_az12.bdate` | Not in future; null allowed |
| `create_date` | DATE | Yes | CRM record creation date | `silver.crm_cust_info.cst_create_date` | Valid date |

**Lineage:** `silver.crm_cust_info` LEFT JOIN `silver.erp_cust_az12` ON `cst_key = cid` LEFT JOIN `silver.erp_loc_a101` ON `cst_key = cid`.

---

## 2. `gold.dim_products`

**Purpose:** Product dimension containing only currently active products (`prd_end_dt IS NULL`). Enriched with ERP category hierarchy.

| Column | Data Type | Nullable | Business Definition | Source / Derivation | Quality Rule |
|---|---|---|---|---|---|
| `product_key` | INT | No | Surrogate key for product dimension | `ROW_NUMBER() OVER (ORDER BY prd_start_dt, prd_key)` | Unique, not null |
| `product_id` | INT | No | Natural product ID from CRM | `silver.crm_prd_info.prd_id` | Unique, not null |
| `product_number` | NVARCHAR(50) | No | Business product key | `silver.crm_prd_info.prd_key` | Not null |
| `product_name` | NVARCHAR(50) | No | Product name | `silver.crm_prd_info.prd_nm` | Not null |
| `category_id` | NVARCHAR(50) | No | Category identifier | `silver.crm_prd_info.cat_id` | Not null; joins `erp_px_cat_g1v2.id` |
| `category` | NVARCHAR(50) | No | Product category name | `silver.erp_px_cat_g1v2.cat`; `'n/a'` if missing | Domain: category or `n/a` |
| `subcategory` | NVARCHAR(50) | No | Product subcategory | `silver.erp_px_cat_g1v2.subcat`; `'n/a'` if missing | Domain: subcategory or `n/a` |
| `maintenance` | NVARCHAR(50) | No | Maintenance classification | `silver.erp_px_cat_g1v2.maintenance`; `'n/a'` if missing | Domain: maintenance or `n/a` |
| `cost` | INT | No | Product cost | `silver.crm_prd_info.prd_cost` (nulls defaulted to 0) | >= 0 |
| `product_line` | NVARCHAR(50) | No | Product line | `silver.crm_prd_info.prd_line` | Domain: `Mountain`, `Road`, `Other Sales`, `Touring`, `n/a` |
| `start_date` | DATE | No | Product validity start date | `silver.crm_prd_info.prd_start_dt` | Valid date |

**Filter:** `WHERE prd_end_dt IS NULL` — returns only currently active products.

**Lineage:** `silver.crm_prd_info` LEFT JOIN `silver.erp_px_cat_g1v2` ON `cat_id = id`.

---

## 3. `gold.fact_sales`

**Purpose:** Sales fact table at order-line grain, linked to customer and product dimensions via surrogate keys. Supports revenue, quantity, and pricing analysis.

| Column | Data Type | Nullable | Business Definition | Source / Derivation | Quality Rule |
|---|---|---|---|---|---|
| `order_number` | NVARCHAR(50) | No | Sales order number | `silver.crm_sales_details.sls_ord_num` | Not null |
| `product_key` | INT | Yes | FK to `gold.dim_products.product_key` | Resolved via `sls_prd_key = product_number` | Should not be null; orphan rows flagged |
| `customer_key` | INT | Yes | FK to `gold.dim_customers.customer_key` | Resolved via `sls_cust_id = customer_id` | Should not be null; orphan rows flagged |
| `order_date` | DATE | Yes | Order date | `silver.crm_sales_details.sls_order_dt` | Not after ship date |
| `ship_date` | DATE | Yes | Ship date | `silver.crm_sales_details.sls_ship_dt` | Not after due date |
| `due_date` | DATE | Yes | Due date | `silver.crm_sales_details.sls_due_dt` | >= ship date |
| `sales_amount` | INT | Yes | Total sales amount | `silver.crm_sales_details.sls_sales` | Equals `quantity * price` |
| `quantity` | INT | Yes | Quantity sold | `silver.crm_sales_details.sls_quantity` | > 0 |
| `price` | INT | Yes | Unit price | `silver.crm_sales_details.sls_price` | >= 0 |

**Lineage:** `silver.crm_sales_details` LEFT JOIN `gold.dim_products` ON `sls_prd_key = product_number` LEFT JOIN `gold.dim_customers` ON `sls_cust_id = customer_id`.

---

## 4. Quality Rules Summary

| Dimension | Rule | Applies To |
|---|---|---|
| Uniqueness | Surrogate and natural keys unique | `dim_customers`, `dim_products` |
| Completeness | Required columns not null | All dimensions; fact keys |
| Validity | Coded values in domain | `gender`, `marital_status`, `product_line` |
| Cleansing | Names trimmed | `dim_customers` |
| Consistency | `sales_amount = quantity * price` | `fact_sales` |
| Date logic | Order ≤ ship ≤ due; no future birthdate | `fact_sales`, `dim_customers` |
| Referential | Fact keys resolve to dimensions | `fact_sales` |
| Enrichment | `n/a` rates monitored | `country`, `gender`, `category` |
