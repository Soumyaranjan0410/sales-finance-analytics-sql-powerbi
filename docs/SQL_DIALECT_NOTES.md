# SQL dialect notes: SQLite → T-SQL

The SQL in `sql/` runs on SQLite (bundled with Python), so the project needs no server. It sticks to ANSI
features (CTEs, window functions, `CASE`, standard joins) wherever possible. Porting it to SQL Server or Azure SQL
means changing the items below.

| Topic | SQLite (as written) | T-SQL equivalent |
|---|---|---|
| Surrogate key | `INTEGER PRIMARY KEY` | `INT IDENTITY(1,1) PRIMARY KEY` |
| Boolean flag | `INTEGER` 0/1 | `BIT` |
| Money | `DECIMAL(14,2)` (stored as REAL, NUMERIC affinity) | `DECIMAL(14,2)` (exact) |
| Drop if exists | `DROP TABLE IF EXISTS t;` | same (SQL Server 2016+) |
| Recursive CTE | `WITH RECURSIVE calendar(d) AS (...)` | `WITH calendar(d) AS (...) ... OPTION (MAXRECURSION 0)` |
| Add a day | `DATE(d, '+1 day')` | `DATEADD(day, 1, d)` |
| Start of month / year | `DATE(d, 'start of month')` | `DATEFROMPARTS(YEAR(d), MONTH(d), 1)` or `DATETRUNC(month, d)` (2022+) |
| Date parts | `CAST(strftime('%Y', d) AS INTEGER)` | `YEAR(d)`, `MONTH(d)`, `DATEPART(quarter, d)` |
| Month / day name | `CASE` expression | `DATENAME(month, d)`, `DATENAME(weekday, d)` |
| ISO weekday | `(CAST(strftime('%w', d) AS INTEGER) + 6) % 7 + 1` | `(DATEPART(weekday, d) + @@DATEFIRST + 5) % 7 + 1` |
| `yyyymmdd` key | `CAST(REPLACE(d, '-', '') AS INTEGER)` | `CONVERT(INT, CONVERT(CHAR(8), d, 112))` |
| `'YYYY-MM'` label | `strftime('%Y-%m', d)` | `FORMAT(d, 'yyyy-MM')` or `CONVERT(CHAR(7), d, 126)` |
| Day difference | `JULIANDAY(b) - JULIANDAY(a)` | `DATEDIFF(day, a, b)` |
| String concatenation | `a \|\| b` | `a + b` or `CONCAT(a, b)` |
| Substring | `SUBSTR(x, 2)` | `SUBSTRING(x, 2, LEN(x))` |
| Trim | `TRIM(x)` | `TRIM(x)` (2017+), else `LTRIM(RTRIM(x))` |
| Top N per group | `ROW_NUMBER() OVER (...)` + `WHERE rn <= N` | same, or `CROSS APPLY (SELECT TOP (N) ...)` |
| Window functions | `SUM/AVG/LAG/RANK/NTILE ... OVER (...)` | identical (2012+) |
| Insert from CTE | `WITH ... INSERT INTO ... SELECT` | same (CTE must come before `INSERT`) |
| Pivot | `SUM(CASE WHEN ...)` | same, or `PIVOT` |
| Bulk load | Python `pandas.DataFrame.to_sql` into `stg_*` | `BULK INSERT`, `bcp`, or Azure Data Factory into a `stg` schema |
| Large fact table | B-tree indexes on FK columns | clustered columnstore index on `fact_sales` |

Integer division: `(m + 2) / 3` truncates in both SQLite and T-SQL, because both operands are integers. Percentages
are written as `100.0 * a / b`, so they use decimal division in both.
