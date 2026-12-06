-- ============================================================
-- Розрахункова робота з освітньої компоненти «Бази даних»
-- Тема: ІС Приватної школи: проєктування бази даних, прототип інтерфейсу та SQL-запити
-- СУБД: MySQL 8.4 LTS
-- Скрипт: 03_queries.sql (SQL-запити до екранів Е1–Е10)
-- ============================================================

USE private_school_db;

-- Тестові параметри сесії для перевірки запитів у MySQL Workbench
-- (у застосунку передаються як параметризовані плейсхолдери :param або ?)
SET @month_start   = '2026-11-01';
SET @month_end     = '2026-11-30';
SET @search_name   = '%';
SET @role_filter   = 'Вчитель';
SET @employee_id   = 1;
SET @student_id    = 1;
SET @enrollment_id = 6;
SET @date_from     = '2026-11-01';
SET @date_to       = '2026-11-30';
SET @teacher_id    = 3;
SET @class_id      = 2;
SET @subject_id    = 1;
SET @cleaner_id    = 10;

-- ============================================================
-- Е1. ГОЛОВНА ПАНЕЛЬ ДИРЕКТОРА (ДАШБОРД)
-- ============================================================

-- Q1.1 Зведені показники школи (лічильники учнів, працівників, уроків і несплаченого боргу)
SELECT
    (SELECT COUNT(id)
     FROM students
     WHERE student_status = 'Навчається') AS 'Кількість учнів',
    (SELECT COUNT(id)
     FROM employees
     WHERE employment_status = 'Працює') AS 'Кількість працівників',
    (SELECT COUNT(id)
     FROM lessons
     WHERE lesson_date BETWEEN @month_start AND @month_end) AS 'Уроки за місяць',
    CONCAT(
        REPLACE(FORMAT(
            (SELECT IFNULL(SUM(tc.amount), 0)
             FROM tuition_charges AS tc
             WHERE tc.billing_month = @month_start AND tc.charge_status = 'Активне')
            -
            (SELECT IFNULL(SUM(p.amount), 0)
             FROM payments AS p
             JOIN tuition_charges AS tc ON tc.id = p.charge_id
             WHERE tc.billing_month = @month_start AND tc.charge_status = 'Активне'),
        2), ',', ' '),
        ' грн'
    ) AS 'Несплачені нарахування';

-- Q1.2 Актуальні внутрішні оголошення для головної панелі
SELECT
    a.id AS 'ID',
    a.content AS 'Оголошення',
    DATE_FORMAT(a.announcement_date, '%d.%m.%Y') AS 'Дата',
    a.audience AS 'Кому адресовано'
FROM announcements AS a
WHERE a.audience IN ('Усім працівникам', 'Адміністрації', 'Вчителям')
ORDER BY a.announcement_date ASC, a.id ASC
LIMIT 5;

-- Q1.3 Останні події в школі (об'єднання заявок та підписаних звітів)
(SELECT
    r.request_date AS sort_date,
    DATE_FORMAT(r.request_date, '%d.%m.%Y') AS 'Дата',
    r.content AS 'Подія',
    e.full_name AS 'Відповідальний'
 FROM requests AS r
 JOIN employees AS e ON e.id = r.requester_id
 WHERE r.id IN (1, 7))
UNION ALL
(SELECT
    sd.document_date AS sort_date,
    DATE_FORMAT(sd.document_date, '%d.%m.%Y') AS 'Дата',
    sd.title AS 'Подія',
    e.full_name AS 'Відповідальний'
 FROM school_documents AS sd
 JOIN employees AS e ON e.id = sd.author_id
 WHERE sd.document_type = 'Звіт')
ORDER BY sort_date DESC
LIMIT 5;

-- ============================================================
-- Е2. КАТАЛОГ ПРАЦІВНИКІВ (ДИРЕКТОР)
-- ============================================================

-- Q2.1 Підрахунок загальної кількості записів для пагінації каталогу працівників
SELECT COUNT(e.id) AS 'Усього записів'
FROM employees AS e
JOIN employee_roles AS er ON er.id = e.role_id
WHERE e.full_name LIKE @search_name
  AND er.role_name = @role_filter;

-- Q2.2 Таблиця працівників із пошуком за ПІБ, фільтрацією, сортуванням та пагінацією (LIMIT/OFFSET)
SELECT
    LPAD(e.id, 3, '0') AS 'ID',
    e.full_name AS 'Працівник',
    er.role_name AS 'Посада',
    CONCAT('+38 0', SUBSTRING(e.phone, 2, 2), ' ',
           SUBSTRING(e.phone, 4, 3), ' ',
           SUBSTRING(e.phone, 7, 2), ' ',
           SUBSTRING(e.phone, 9, 2)) AS 'Телефон',
    REPLACE(FORMAT(IFNULL(e.salary_rate, 0), 2), '.', ',') AS 'Ставка',
    e.employment_status AS 'Статус'
FROM employees AS e
JOIN employee_roles AS er ON er.id = e.role_id
WHERE e.full_name LIKE @search_name
  AND er.role_name = @role_filter
ORDER BY e.id ASC
LIMIT 10 OFFSET 0;

-- ============================================================
-- Е3. КАРТКА ПРАЦІВНИКА ТА КАРТКА УЧНЯ (JOIN >= 3 ТАБЛИЦЬ, LEFT JOIN)
-- ============================================================

-- Q3.1 Детальні дані модального вікна «Картка працівника»
SELECT
    LPAD(e.id, 3, '0') AS 'ID',
    e.full_name AS 'ПІБ',
    IFNULL(e.education, '—') AS 'Освіта',
    DATE_FORMAT(e.birth_date, '%d.%m.%Y') AS 'Дата народження',
    CONCAT('+38 0', SUBSTRING(e.phone, 2, 2), ' ',
           SUBSTRING(e.phone, 4, 3), ' ',
           SUBSTRING(e.phone, 7, 2), ' ',
           SUBSTRING(e.phone, 9, 2)) AS 'Телефон',
    er.role_name AS 'Посада',
    DATE_FORMAT(e.hire_date, '%d.%m.%Y') AS 'Дата прийняття',
    FORMAT(IFNULL(e.salary_rate, 0), 2) AS 'Ставка',
    CONCAT(ROUND(IFNULL(e.workload, 0), 0), ' год') AS 'Навантаження (год./тиж.)',
    IFNULL(DATE_FORMAT(e.medical_exam_until, '%d.%m.%Y'), '—') AS 'Мед. огляд дійсний до',
    IFNULL(e.address, '—') AS 'Адреса'
FROM employees AS e
JOIN employee_roles AS er ON er.id = e.role_id
WHERE e.id = @employee_id;

-- Q3.2 Детальні дані модального вікна «Картка учня» з поточним класом (JOIN >= 3 таблиць + LEFT JOIN)
SELECT
    LPAD(s.id, 3, '0') AS 'ID',
    s.full_name AS 'ПІБ',
    DATE_FORMAT(s.birth_date, '%d.%m.%Y') AS 'Дата народження',
    IFNULL(c.class_name, 'Не зараховано') AS 'Клас',
    IFNULL(DATE_FORMAT(en.enrollment_date, '%d.%m.%Y'), '—') AS 'Дата зарахування',
    s.student_status AS 'Статус',
    s.guardian_name AS 'ПІБ представника',
    s.guardian_phone AS 'Телефон представника',
    s.contract_number AS 'Номер договору',
    IFNULL(s.medical_group, '—') AS 'Медична група',
    IFNULL(s.address, '—') AS 'Адреса'
FROM students AS s
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c ON c.id = en.class_id
WHERE s.id = @student_id;

-- ============================================================
-- Е4. ФОРМА ДОДАВАННЯ ВИТРАТИ ШКОЛИ (БУХГАЛТЕР)
-- ============================================================

-- Q4.1 Завантаження списку категорій витрат із довідника для випадаючого списку
SELECT
    ec.id AS 'ID',
    ec.category_name AS 'Категорія'
FROM expense_categories AS ec
ORDER BY ec.id ASC;

-- Q4.2 Реєстрація нової господарської витрати школи
INSERT INTO expenses (expense_date, category_id, description, amount, note)
VALUES ('2026-11-05', 3, 'Маркери та губки для дошок', 650.00, 'Для навчальних кабінетів');

-- ============================================================
-- Е5. ФОРМА РЕДАГУВАННЯ ПРАЦІВНИКА
-- ============================================================

-- Q5.1 Отримання поточних даних працівника для попереднього заповнення форми
SELECT
    e.id AS 'ID',
    e.full_name AS 'ПІБ працівника',
    e.education AS 'Освіта',
    e.birth_date AS 'Дата народження',
    e.phone AS 'Телефон',
    e.role_id AS 'ID посади',
    e.hire_date AS 'Дата прийняття',
    e.salary_rate AS 'Ставка',
    e.workload AS 'Навантаження',
    e.medical_exam_until AS 'Мед. огляд дійсний до',
    e.address AS 'Адреса',
    e.employment_status AS 'Статус'
FROM employees AS e
WHERE e.id = @employee_id;

-- Q5.2 Оновлення кадрових даних працівника після редагування
UPDATE employees
SET phone = '0671112233',
    salary_rate = 0.50,
    workload = 22.00,
    medical_exam_until = '2027-08-15'
WHERE id = @employee_id;

-- ============================================================
-- Е6. СКАСУВАННЯ ЗАРАХУВАННЯ / ВИДАЛЕННЯ ЗАПИСУ (СЕКРЕТАР)
-- ============================================================

-- Q6.1 Перевірка наслідків скасування зарахування (наявність активних нарахувань через EXISTS)
SELECT
    en.id AS 'ID зарахування',
    s.full_name AS 'Учень',
    c.class_name AS 'Клас',
    CASE
        WHEN EXISTS (
            SELECT 1
            FROM tuition_charges AS tc
            WHERE tc.student_id = s.id
              AND tc.charge_status = 'Активне'
        ) THEN 'Є активні нарахування (потрібна звірка бухгалтера)'
        ELSE 'Активних нарахувань немає'
    END AS 'Наслідки скасування'
FROM enrollments AS en
JOIN students AS s ON s.id = en.student_id
JOIN classes AS c ON c.id = en.class_id
WHERE en.id = @enrollment_id;

-- Q6.2 «М'яке» скасування зарахування без видалення історії навчання
UPDATE enrollments
SET enrollment_status = 'Скасоване',
    end_date = '2026-10-15'
WHERE id = @enrollment_id;

-- Q6.3 Фізичне видалення помилково створеної витрати (приклад DELETE)
DELETE FROM expenses
WHERE description = 'Маркери та губки для дошок'
  AND expense_date = '2026-11-05';

-- ============================================================
-- Е7. ФІНАНСОВІ ЗВІТИ ЗА ПЕРІОД (БУХГАЛТЕР)
-- ============================================================

-- Q7.1 Звіт за платежами за період у розрізі дат та класів (GROUP BY + JOIN >= 4 таблиць)
SELECT
    DATE_FORMAT(p.payment_date, '%d.%m.%Y') AS 'Дата',
    IFNULL(c.class_name, '—') AS 'Клас',
    CONCAT(REPLACE(FORMAT(SUM(p.amount), 2), ',', ' '), ' грн') AS 'Загальна сума надходжень'
FROM payments AS p
JOIN tuition_charges AS tc ON tc.id = p.charge_id
JOIN students AS s ON s.id = tc.student_id
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c ON c.id = en.class_id
WHERE p.payment_date BETWEEN @date_from AND @date_to
GROUP BY p.payment_date, c.class_name
ORDER BY p.payment_date ASC, c.class_name ASC;

-- Q7.2 Звіт за витратами школи за категоріями (GROUP BY + HAVING + віконна функція RANK)
SELECT
    ec.category_name AS 'Категорія',
    COUNT(ex.id) AS 'Кількість операцій',
    CONCAT(REPLACE(FORMAT(SUM(ex.amount), 2), ',', ' '), ' грн') AS 'Загальна сума',
    RANK() OVER (ORDER BY SUM(ex.amount) DESC) AS 'Рейтинг витрат'
FROM expense_categories AS ec
JOIN expenses AS ex ON ex.category_id = ec.id
WHERE ex.expense_date BETWEEN @date_from AND @date_to
GROUP BY ec.id, ec.category_name
HAVING SUM(ex.amount) > 0
ORDER BY SUM(ex.amount) DESC;

-- Q7.3 Звіт за зарплатою працівників за обраний місяць
SELECT
    e.full_name AS 'ПІБ працівника',
    er.role_name AS 'Посада',
    COUNT(pr.id) AS 'Кількість виплат',
    CONCAT(REPLACE(FORMAT(SUM(pr.amount), 2), ',', ' '), ' грн') AS 'Загальна сума'
FROM payroll AS pr
JOIN employees AS e ON e.id = pr.employee_id
JOIN employee_roles AS er ON er.id = e.role_id
WHERE pr.payroll_month BETWEEN :date_from AND :date_to
  AND pr.payment_status = 'Виплачено'GROUP BY e.id, e.full_name, er.role_name
ORDER BY SUM(pr.amount) DESC, e.full_name ASC;

-- Q7.4 Звіт «Несплачені нарахування» (CTE + LEFT JOIN)
WITH paid_per_charge AS (
    SELECT
        p.charge_id,
        SUM(p.amount) AS total_paid
    FROM payments AS p
    GROUP BY p.charge_id
)
SELECT
    s.full_name AS 'ПІБ учня',
    IFNULL(c.class_name, '—') AS 'Клас',
    CONCAT(
        CASE MONTH(tc.billing_month)
            WHEN 1 THEN 'Січень' WHEN 2 THEN 'Лютий' WHEN 3 THEN 'Березень'
            WHEN 4 THEN 'Квітень' WHEN 5 THEN 'Травень' WHEN 6 THEN 'Червень'
            WHEN 7 THEN 'Липень' WHEN 8 THEN 'Серпень' WHEN 9 THEN 'Вересень'
            WHEN 10 THEN 'Жовтень' WHEN 11 THEN 'Листопад' WHEN 12 THEN 'Грудень'
        END,
        ' ', YEAR(tc.billing_month)
    ) AS 'Місяць',
    CONCAT(REPLACE(FORMAT(tc.amount - IFNULL(ppc.total_paid, 0), 2), ',', ' '), ' грн') AS 'Сума боргу'
FROM tuition_charges AS tc
JOIN students AS s ON s.id = tc.student_id
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c ON c.id = en.class_id
LEFT JOIN paid_per_charge AS ppc ON ppc.charge_id = tc.id
WHERE tc.charge_status = 'Активне'
  AND (tc.amount - IFNULL(ppc.total_paid, 0)) > 0
ORDER BY (tc.amount - IFNULL(ppc.total_paid, 0)) ASC, s.full_name ASC;

-- ============================================================
-- Е8. ОФОРМЛЕННЯ ПЛАТЕЖУ ЗА НАВЧАННЯ (ТРАНЗАКЦІЯ)
-- ============================================================

-- Q8.1 Журнал платежів із фільтрацією за місяцем, ПІБ учня та квитанцією
SELECT
    DATE_FORMAT(p.payment_date, '%d.%m.%Y') AS 'Дата',
    s.full_name AS 'ПІБ учня',
    CONCAT(REPLACE(FORMAT(p.amount, 2), ',', ' '), ' грн') AS 'Сума',
    p.payment_method AS 'Спосіб оплати',
    p.receipt_number AS 'Квитанція',
    IFNULL(p.note, '—') AS 'Примітка'
FROM payments AS p
JOIN tuition_charges AS tc ON tc.id = p.charge_id
JOIN students AS s ON s.id = tc.student_id
WHERE tc.billing_month = :month_start
  AND s.full_name LIKE :student_search
  AND p.receipt_number LIKE :receipt_search
ORDER BY p.payment_date ASC, p.id ASC;
-- Q8.2 Атомарна реєстрація платежу з блокуванням рядка нарахування (транзакція)
START TRANSACTION;

SELECT tc.amount INTO @charge_total
FROM tuition_charges AS tc
WHERE tc.id = 10 AND tc.charge_status = 'Активне'
FOR UPDATE;

SELECT IFNULL(SUM(p.amount), 0) INTO @already_paid
FROM payments AS p
WHERE p.charge_id = 10;

INSERT INTO payments (charge_id, amount, payment_date, payment_method, receipt_number, note)
SELECT 10, 5000.00, '2026-11-05', 'Картка', '12265', 'Оплата за листопад 2026'
WHERE @charge_total IS NOT NULL
  AND (@already_paid + 5000.00) <= @charge_total;

COMMIT;

-- ============================================================
-- Е9–Е10. ДОДАТКОВІ ЕКРАНИ ЗА РОЛЯМИ (ВЧИТЕЛЬ, ПРИБИРАЛЬНИК)
-- ============================================================

-- Q9.1 Журнал оцінок учнів класу за предметом і датою уроку
SELECT
    s.full_name AS 'Учень',
    DATE_FORMAT(l.lesson_date, '%d.%m.%Y') AS 'Дата',
    sub.subject_name AS 'Предмет',
    g.score AS 'Бал',
    g.grade_type AS 'Тип оцінки',
    IFNULL(g.comment, '—') AS 'Коментар'
FROM grades AS g
JOIN students AS s ON s.id = g.student_id
JOIN lessons AS l ON l.id = g.lesson_id
JOIN subjects AS sub ON sub.id = l.subject_id
JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
WHERE l.teacher_id = :teacher_id
  AND en.class_id = :class_id
  AND l.subject_id = :subject_id
  AND l.lesson_date = :lesson_date
ORDER BY s.full_name ASC;

-- Q9.2 Пошук активних учнів, які ще не мають жодного оцінювання (LEFT JOIN ... IS NULL)
SELECT
    LPAD(s.id, 3, '0') AS 'ID',
    s.full_name AS 'ПІБ учня'
FROM students AS s
LEFT JOIN grades AS g ON g.student_id = s.id
WHERE g.id IS NULL
  AND s.student_status = 'Навчається'
ORDER BY s.full_name ASC;

-- Q10.1 Список заявок прибиральника на екрані «Мої заявки» з оцінкою терміновості через CASE (Е10)
SELECT
    ROW_NUMBER() OVER (ORDER BY r.id ASC) AS 'Номер',
    DATE_FORMAT(r.request_date, '%d.%m.%Y') AS 'Дата',
    r.content AS 'Зміст',
    r.request_status AS 'Статус',
    CASE
        WHEN r.request_status = 'Схвалено' THEN 'Готово до видачі'
        WHEN r.request_status = 'Очікує' THEN 'На розгляді адміністратора'
        ELSE 'Відхилено'
    END AS 'Примітка статусу'
FROM requests AS r
WHERE r.requester_id = @cleaner_id
  AND r.request_date >= '2026-11-01'
ORDER BY r.id ASC;