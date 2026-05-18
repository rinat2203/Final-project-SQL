CREATE DATABASE customers_transactions;
UPDATE customers SET Age = NULL WHERE Age = '';
UPDATE customers SET Gender = NULL WHERE Gender = '';
ALTER TABLE customers MODIFY Age INT NULL;

CREATE TABLE Transactions (
date_new DATE,
Id_check INT,
ID_client INT,
Count_products DECIMAL(10,3),
Sum_payment DECIMAL(10.2)
);

LOAD DATA INFILE "C:\\ProgramData\\MySQL\\MySQL Server 8.0\\Uploads\\TRANSACTIONS_final.csv"
INTO TABLE Transactions
FIELDS TERMINATED BY ','
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SHOW VARIABLES LIKE 'secure_file_priv';


-- 1. список клиентов с непрерывной историей
WITH monthly_activity AS (
    SELECT
        ID_client,
        DATE_FORMAT(date_new, '%Y-%m') AS month_period
    FROM Transactions
    WHERE date_new >= '2015-06-01'
      AND date_new < '2016-06-01'
    GROUP BY
        ID_client,
        DATE_FORMAT(date_new, '%Y-%m')
),

regular_clients AS (
    SELECT
        ID_client
    FROM monthly_activity
    GROUP BY ID_client
    HAVING COUNT(DISTINCT month_period) = 12
)

SELECT
    t.ID_client,
    AVG(t.Sum_payment) AS avg_check,
    SUM(t.Sum_payment) / 12 AS avg_month_sum,
    COUNT(*) AS total_operations
FROM Transactions t
JOIN regular_clients r
    ON t.ID_client = r.ID_client
WHERE t.date_new >= '2015-06-01'
  AND t.date_new < '2016-06-01'
GROUP BY t.ID_client
ORDER BY t.ID_client;


-- 2. информация в разрезе месяцев
WITH month_gender AS (
    SELECT
        DATE_FORMAT(t.date_new, '%Y-%m') AS month_period,
        COALESCE(c.Gender, 'NA') AS gender,
        COUNT(*) AS operations_count,
        SUM(t.Sum_payment) AS total_sum,
        AVG(t.Sum_payment) AS avg_check,
        COUNT(DISTINCT t.ID_client) AS clients_count
    FROM Transactions t
    LEFT JOIN customers c
        ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01'
      AND t.date_new < '2016-06-01'
    GROUP BY
        DATE_FORMAT(t.date_new, '%Y-%m'),
        COALESCE(c.Gender, 'NA')
),

month_total AS (
    SELECT
        month_period,
        SUM(operations_count) AS month_operations,
        SUM(total_sum) AS month_sum,
        SUM(clients_count) AS month_clients
    FROM month_gender
    GROUP BY month_period
),

year_total AS (
    SELECT
        COUNT(*) AS year_operations,
        SUM(Sum_payment) AS year_sum
    FROM Transactions
    WHERE date_new >= '2015-06-01'
      AND date_new < '2016-06-01'
)

SELECT
    mg.month_period,
    mg.gender,

    ROUND(mt.month_sum / mt.month_operations, 2) AS avg_check_month,
    mt.month_operations AS operations_in_month,
    mt.month_clients AS clients_in_month,

    ROUND(mt.month_operations / yt.year_operations * 100, 2) AS operations_share_year_percent,
    ROUND(mt.month_sum / yt.year_sum * 100, 2) AS sum_share_year_percent,

    ROUND(mg.operations_count / mt.month_operations * 100, 2) AS gender_operations_percent,
    ROUND(mg.total_sum / mt.month_sum * 100, 2) AS gender_sum_percent

FROM month_gender mg
JOIN month_total mt
    ON mg.month_period = mt.month_period
CROSS JOIN year_total yt
ORDER BY mg.month_period, mg.gender;


-- 3. вывести % соотношение M/F/NA в каждом месяце с их долей затрат
WITH base AS (
    SELECT
        t.ID_client,
        t.Sum_payment,
        t.date_new,

        CASE
            WHEN c.Age IS NULL THEN 'NA'
            WHEN c.Age < 20 THEN '0-19'
            WHEN c.Age BETWEEN 20 AND 29 THEN '20-29'
            WHEN c.Age BETWEEN 30 AND 39 THEN '30-39'
            WHEN c.Age BETWEEN 40 AND 49 THEN '40-49'
            WHEN c.Age BETWEEN 50 AND 59 THEN '50-59'
            WHEN c.Age BETWEEN 60 AND 69 THEN '60-69'
            ELSE '70+'
        END AS age_group,

        CASE
            WHEN t.date_new >= '2015-06-01' AND t.date_new < '2015-09-01' THEN 'Q1'
            WHEN t.date_new >= '2015-09-01' AND t.date_new < '2015-12-01' THEN 'Q2'
            WHEN t.date_new >= '2015-12-01' AND t.date_new < '2016-03-01' THEN 'Q3'
            WHEN t.date_new >= '2016-03-01' AND t.date_new < '2016-06-01' THEN 'Q4'
        END AS quarter_period
    FROM Transactions t
    LEFT JOIN customers c
        ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01'
      AND t.date_new < '2016-06-01'
),

age_total AS (
    SELECT
        age_group,
        SUM(Sum_payment) AS total_sum,
        COUNT(*) AS total_operations
    FROM base
    GROUP BY age_group
),

quarter_age AS (
    SELECT
        quarter_period,
        age_group,
        SUM(Sum_payment) AS quarter_sum,
        COUNT(*) AS quarter_operations,
        AVG(Sum_payment) AS avg_check
    FROM base
    GROUP BY quarter_period, age_group
),

quarter_total AS (
    SELECT
        quarter_period,
        SUM(Sum_payment) AS all_quarter_sum,
        COUNT(*) AS all_quarter_operations
    FROM base
    GROUP BY quarter_period
)

SELECT
    qa.quarter_period,
    qa.age_group,

    at.total_sum AS total_sum_for_year,
    at.total_operations AS total_operations_for_year,

    qa.quarter_sum,
    qa.quarter_operations,
    ROUND(qa.avg_check, 2) AS avg_check_quarter,

    ROUND(qa.quarter_sum / qt.all_quarter_sum * 100, 2) AS quarter_sum_percent,
    ROUND(qa.quarter_operations / qt.all_quarter_operations * 100, 2) AS quarter_operations_percent

FROM quarter_age qa
JOIN age_total at
    ON qa.age_group = at.age_group
JOIN quarter_total qt
    ON qa.quarter_period = qt.quarter_period
ORDER BY
    qa.quarter_period,
    qa.age_group;

