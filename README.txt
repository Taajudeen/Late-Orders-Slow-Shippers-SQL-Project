FSA-SQL-O1 — ADVANCED LEVEL
Project: Late Orders and Slow Shippers: Order Fulfilment Analysis in SQL

DELIVERABLES
1. MyWind_Order_Fulfilment_Advanced_SQL_ReviewReady.sql
   - Commented SQL for the available MyWind schema.
   - Includes monthly sales, shipping performance, freight, employee,
     customer, inventory movement and category sales analysis.
   - Creates v_order_fulfilment and v_product_stock.
   - Includes SLA table structure and comparison query.
   - Includes three-order manual reconciliation queries.
   - Includes a SELECT for exporting the fulfilment view to Excel.
   - Includes monthly shipped-rate / shipping-duration chart data.
   - Includes data availability checks and limitations.

2. MyWind_Order_Fulfilment_Project_Report.docx
   - Results summary, findings, methodology and limitations.

3. MyWind_Order_Fulfilment_Analysis_Dashboard.xlsx
   - Dashboard and supporting analysis based on the results supplied.

IMPORTANT DATA LIMITATIONS
- orders.required_date is absent, so late orders, on-time rate,
  overdue days, category late rate, and late-order rankings cannot
  be calculated accurately.
- products.units_in_stock is absent, so actual stock on hand cannot
  be compared with reorder_level.
- Approved shipper SLA target values were not supplied. Do not invent
  target_days or claim the SLA comparison is complete.
- The existing MyWind database has been retained; no replacement
  dataset has been introduced.

BEFORE REVIEW
1. Select the northwind schema in MySQL Workbench.
2. Run the SQL script section by section.
3. Run Section 16 and record the three calculated order totals.
4. Compare those totals with the view totals; investigate any mismatch.
5. Run Section 17 and export the result grid to CSV/Excel.
6. Explain the missing required_date and units_in_stock fields honestly.
7. Do not label shipped percentage as late rate.
