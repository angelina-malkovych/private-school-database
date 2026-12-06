-- ============================================================
-- Розрахункова робота з освітньої компоненти «Бази даних»
-- Тема: ІС Приватної школи: проєктування бази даних, прототип інтерфейсу та SQL-запити
-- СУБД: MySQL 8.4 LTS
-- Скрипт: 04_objects.sql (Об'єкти БД: VIEW, транзакція, тригер, індекс, ролі)
-- ============================================================

USE private_school_db;
USE private_school_db;
-- ============================================================
-- 1. ПРЕДСТАВЛЕННЯ (VIEW) ДЛЯ НАЙСКЛАДНІШИХ ЕКРАНІВ
-- ============================================================

-- 1.1 Представлення для екрана Е3 («Картка учня» та таблиця «Учні та класи»)
-- Об'єднує персональні дані учня з його активним зарахуванням, класом та сумою поточного боргу
DROP VIEW IF EXISTS v_student_card_summary;

CREATE VIEW v_student_card_summary AS
SELECT
    s.id AS student_id,
    LPAD(s.id, 3, '0') AS formatted_id,
    s.full_name AS student_name,
    s.birth_date,
    IFNULL(c.class_name, 'Не зараховано') AS class_name,
    en.enrollment_date,
    s.student_status,
    s.guardian_name,
    s.guardian_phone,
    s.contract_number,
    IFNULL(s.medical_group, '—') AS medical_group,
    IFNULL(s.address, '—') AS address,
    IFNULL((
        SELECT SUM(tc.amount)
        FROM tuition_charges AS tc
        WHERE tc.student_id = s.id AND tc.charge_status = 'Активне'
    ), 0.00)
    -
    IFNULL((
        SELECT SUM(p.amount)
        FROM payments AS p
        JOIN tuition_charges AS tc ON tc.id = p.charge_id
        WHERE tc.student_id = s.id AND tc.charge_status = 'Активне'
    ), 0.00) AS current_debt
FROM students AS s
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c
    ON c.id = en.class_id;

-- Приклад запиту екрана Е3 до представлення v_student_card_summary:
SELECT
    formatted_id AS 'ID',
    student_name AS 'ПІБ',
    DATE_FORMAT(birth_date, '%d.%m.%Y') AS 'Дата народження',
    class_name AS 'Клас',
    IFNULL(DATE_FORMAT(enrollment_date, '%d.%m.%Y'), '—') AS 'Дата зарахування',
    student_status AS 'Статус',
    guardian_name AS 'ПІБ представника',
    guardian_phone AS 'Телефон представника',
    contract_number AS 'Номер договору',
    medical_group AS 'Медична група',
    address AS 'Адреса',
    CONCAT(REPLACE(FORMAT(current_debt, 2), ',', ' '), ' грн') AS 'Поточний борг'
FROM v_student_card_summary
WHERE student_id = 1;


-- 1.2 Представлення для екрана Е7 (Фінансовий звіт «Несплачені нарахування»)
-- Агрегує активні нарахування за навчання, здійснені платежі та розраховує залишок боргу
DROP VIEW IF EXISTS v_unpaid_tuition_report;

CREATE VIEW v_unpaid_tuition_report AS
SELECT
    tc.id AS charge_id,
    s.id AS student_id,
    s.full_name AS student_name,
    IFNULL(c.class_name, '—') AS class_name,
    tc.billing_month,
    tc.amount AS charged_amount,
    IFNULL(SUM(p.amount), 0.00) AS paid_amount,
    (tc.amount - IFNULL(SUM(p.amount), 0.00)) AS debt_amount
FROM tuition_charges AS tc
JOIN students AS s ON s.id = tc.student_id
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c ON c.id = en.class_id
LEFT JOIN payments AS p ON p.charge_id = tc.id
WHERE tc.charge_status = 'Активне'
GROUP BY
    tc.id, s.id, s.full_name, c.class_name, tc.billing_month, tc.amount
HAVING (tc.amount - IFNULL(SUM(p.amount), 0.00)) > 0;

-- Приклад запиту екрана Е7 до представлення v_unpaid_tuition_report:
SELECT
    student_name AS 'ПІБ учня',
    class_name AS 'Клас',
    CONCAT(
        CASE MONTH(billing_month)
            WHEN 1 THEN 'Січень' WHEN 2 THEN 'Лютий' WHEN 3 THEN 'Березень'
            WHEN 4 THEN 'Квітень' WHEN 5 THEN 'Травень' WHEN 6 THEN 'Червень'
            WHEN 7 THEN 'Липень' WHEN 8 THEN 'Серпень' WHEN 9 THEN 'Вересень'
            WHEN 10 THEN 'Жовтень' WHEN 11 THEN 'Листопад' WHEN 12 THEN 'Грудень'
        END,
        ' ', YEAR(billing_month)
    ) AS 'Місяць',
    CONCAT(REPLACE(FORMAT(debt_amount, 2), ',', ' '), ' грн') AS 'Сума боргу'
FROM v_unpaid_tuition_report
WHERE billing_month = '2026-11-01'
ORDER BY debt_amount ASC, student_name ASC;


-- ============================================================
-- 2. ТРАНЗАКЦІЯ ДЛЯ ЕКРАНА Е8 ТА ЗБЕРЕЖЕНА ПРОЦЕДУРА ОФОРМЛЕННЯ ПЛАТЕЖУ
-- ============================================================

-- Збережена процедура атомарно реєструє платіж за навчання:
-- 1) блокує рядок нарахування (FOR UPDATE) для захисту від паралельних оплат;
-- 2) перевіряє існування активного нарахування та чи не перевищує платіж залишок боргу;
-- 3) виконує ROLLBACK при порушенні умов або COMMIT при успіху.
DROP PROCEDURE IF EXISTS sp_register_tuition_payment;

DELIMITER //

CREATE PROCEDURE sp_register_tuition_payment(
    IN p_charge_id INT,
    IN p_amount DECIMAL(10, 2),
    IN p_payment_date DATE,
    IN p_payment_method ENUM('Готівка', 'Картка', 'На рахунок школи'),
    IN p_receipt_number VARCHAR(30),
    IN p_note VARCHAR(255)
)
BEGIN
    DECLARE v_charged DECIMAL(10, 2) DEFAULT NULL;
    DECLARE v_paid DECIMAL(10, 2) DEFAULT 0.00;
    DECLARE v_status VARCHAR(20) DEFAULT NULL;

    -- Обробник винятків SQL: у разі будь-якої помилки відкочуємо транзакцію
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Блокування рядка нарахування на час перевірки та вставки платежу
    SELECT tc.amount, tc.charge_status
    INTO v_charged, v_status
    FROM tuition_charges AS tc
    WHERE tc.id = p_charge_id
    FOR UPDATE;

    -- Перевірка 1: чи існує нарахування і чи воно активне
    IF v_charged IS NULL OR v_status <> 'Активне' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Помилка: нарахування не знайдено або воно скасоване.';
    END IF;

    -- Підрахунок уже сплаченої суми за цим нарахуванням
    SELECT IFNULL(SUM(p.amount), 0.00)
    INTO v_paid
    FROM payments AS p
    WHERE p.charge_id = p_charge_id;

    -- Перевірка 2: сума платежу має бути додатною і не перевищувати залишок боргу
    IF p_amount <= 0 OR (v_paid + p_amount) > v_charged THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Помилка: сума платежу некоректна або перевищує залишок боргу.';
    END IF;

    -- Реєстрація платежу
    INSERT INTO payments (charge_id, amount, payment_date, payment_method, receipt_number, note)
    VALUES (p_charge_id, p_amount, p_payment_date, p_payment_method, p_receipt_number, p_note);

    COMMIT;
END //

DELIMITER ;

-- Тестовий виклик процедури для екрана Е8 (оплата залишку 2 500 грн за нарахуванням №2 Лубів І.П.):
-- CALL sp_register_tuition_payment(2, 2500.00, '2026-11-06', 'Картка', '12270', 'Доплата за листопад');


-- ============================================================
-- 3. ТРИГЕР КОНТРОЛЮ ЦІЛІСНОСТІ ФІНАНСОВИХ ОПЕРАЦІЙ
-- ============================================================

-- Тригер BEFORE INSERT на таблицю payments гарантує, що навіть при прямій
-- вставці (оминаючи процедуру) неможливо оплатити скасоване нарахування
-- або внести суму, більшу за залишок боргу.
DROP TRIGGER IF EXISTS trg_payments_before_insert;

DELIMITER //

CREATE TRIGGER trg_payments_before_insert
BEFORE INSERT ON payments
FOR EACH ROW
BEGIN
    DECLARE v_charged DECIMAL(10, 2);
    DECLARE v_status VARCHAR(20);
    DECLARE v_already_paid DECIMAL(10, 2);

    SELECT tc.amount, tc.charge_status
    INTO v_charged, v_status
    FROM tuition_charges AS tc
    WHERE tc.id = NEW.charge_id;

    IF v_status <> 'Активне' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Заборонено: неможливо провести платіж за скасованим нарахуванням.';
    END IF;

    SELECT IFNULL(SUM(p.amount), 0.00)
    INTO v_already_paid
    FROM payments AS p
    WHERE p.charge_id = NEW.charge_id;

    IF (v_already_paid + NEW.amount) > v_charged THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Заборонено: загальна сума платежів перевищує суму нарахування.';
    END IF;
END //

DELIMITER ;


-- ============================================================
-- 4. ІНДЕКС ДЛЯ НАЙВАЖЧОГО ЗАПИТУ ТА ПОРІВНЯННЯ EXPLAIN ДО І ПІСЛЯ
-- ============================================================

-- Найважчий аналітичний запит екрана Е7 (Q7.1 — Звіт за платежами за період у розрізі дат та класів)
-- Виконує фільтрацію за діапазоном дат p.payment_date BETWEEN ... та групування за датою.

-- Крок 1: Перевірка плану виконання ДО створення складеного індексу
-- (Якщо індекс ще не створено, MySQL виконує повне сканування таблиці payments — type: ALL)
EXPLAIN
SELECT
    DATE_FORMAT(p.payment_date, '%d.%m.%Y') AS 'Дата',
    IFNULL(c.class_name, '—') AS 'Клас',
    SUM(p.amount) AS 'Загальна сума надходжень'
FROM payments AS p
JOIN tuition_charges AS tc ON tc.id = p.charge_id
JOIN students AS s ON s.id = tc.student_id
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c ON c.id = en.class_id
WHERE p.payment_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY p.payment_date, c.class_name;

-- Крок 2: Створення покриваючого складеного індексу за датою платежу, нарахуванням і сумою
CREATE INDEX idx_payments_date_charge_amount
ON payments (payment_date, charge_id, amount);

-- Крок 3: Перевірка плану виконання ПІСЛЯ створення індексу
-- (Оптимізатор використовує range-сканування індексу idx_payments_date_charge_amount та Using index)
EXPLAIN
SELECT
    DATE_FORMAT(p.payment_date, '%d.%m.%Y') AS 'Дата',
    IFNULL(c.class_name, '—') AS 'Клас',
    SUM(p.amount) AS 'Загальна сума надходжень'
FROM payments AS p
JOIN tuition_charges AS tc ON tc.id = p.charge_id
JOIN students AS s ON s.id = tc.student_id
LEFT JOIN enrollments AS en
    ON en.student_id = s.id AND en.enrollment_status = 'Активне'
LEFT JOIN classes AS c ON c.id = en.class_id
WHERE p.payment_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY p.payment_date, c.class_name;


-- ============================================================
-- 5. КОРИСТУВАЧІ БД ТА РОЗМЕЖУВАННЯ ПРИВІЛЕЇВ ЗА РОЛЯМИ
-- ============================================================

-- Видалення користувачів при повторному запуску скрипта
DROP USER IF EXISTS 'school_director'@'localhost';
DROP USER IF EXISTS 'school_accountant'@'localhost';
DROP USER IF EXISTS 'school_teacher'@'localhost';
DROP USER IF EXISTS 'school_cleaner'@'localhost';

-- 5.1 Директор: повний перегляд усіх таблиць і представлень + управління оголошеннями та наказами
CREATE USER 'school_director'@'localhost' IDENTIFIED BY 'Dir_Str0ngPass!2026';
GRANT SELECT ON private_school_db.* TO 'school_director'@'localhost';
GRANT INSERT, UPDATE, DELETE ON private_school_db.announcements TO 'school_director'@'localhost';
GRANT INSERT, UPDATE ON private_school_db.school_documents TO 'school_director'@'localhost';

-- 5.2 Бухгалтер: повний доступ до фінансових таблиць, представлень та процедури реєстрації платежів;
-- лише читання довідників учнів, класів та працівників (заборонено змінювати оцінки чи кадри)
CREATE USER 'school_accountant'@'localhost' IDENTIFIED BY 'Acc_Str0ngPass!2026';
GRANT SELECT ON private_school_db.students TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.classes TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.enrollments TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.employees TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.employee_roles TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.announcements TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.v_student_card_summary TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.v_unpaid_tuition_report TO 'school_accountant'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.tuition_charges TO 'school_accountant'@'localhost';
GRANT SELECT, INSERT ON private_school_db.payments TO 'school_accountant'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON private_school_db.expenses TO 'school_accountant'@'localhost';
GRANT SELECT ON private_school_db.expense_categories TO 'school_accountant'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON private_school_db.payroll TO 'school_accountant'@'localhost';
GRANT SELECT, INSERT ON private_school_db.requests TO 'school_accountant'@'localhost';
GRANT EXECUTE ON PROCEDURE private_school_db.sp_register_tuition_payment TO 'school_accountant'@'localhost';

-- 5.3 Вчитель: перегляд учнів, розкладу та оголошень; ведення уроків, оцінок, відвідуваності, ДЗ і заявок
CREATE USER 'school_teacher'@'localhost' IDENTIFIED BY 'Tch_Str0ngPass!2026';
GRANT SELECT ON private_school_db.students TO 'school_teacher'@'localhost';
GRANT SELECT ON private_school_db.classes TO 'school_teacher'@'localhost';
GRANT SELECT ON private_school_db.enrollments TO 'school_teacher'@'localhost';
GRANT SELECT ON private_school_db.subjects TO 'school_teacher'@'localhost';
GRANT SELECT ON private_school_db.rooms TO 'school_teacher'@'localhost';
GRANT SELECT ON private_school_db.timetable TO 'school_teacher'@'localhost';
GRANT SELECT ON private_school_db.announcements TO 'school_teacher'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.lessons TO 'school_teacher'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON private_school_db.grades TO 'school_teacher'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.attendance TO 'school_teacher'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON private_school_db.homework TO 'school_teacher'@'localhost';
GRANT SELECT, INSERT ON private_school_db.requests TO 'school_teacher'@'localhost';

-- 5.4 Прибиральник (обмежена роль): перегляд приміщень та оголошень, оновлення статусу своїх завдань,
-- створення заявок на інвентар (доступ до фінансів, оцінок та персональних даних учнів відсутній)
CREATE USER 'school_cleaner'@'localhost' IDENTIFIED BY 'Cln_Str0ngPass!2026';
GRANT SELECT ON private_school_db.rooms TO 'school_cleaner'@'localhost';
GRANT SELECT ON private_school_db.announcements TO 'school_cleaner'@'localhost';
GRANT SELECT, UPDATE (task_status, comment) ON private_school_db.cleaning_tasks TO 'school_cleaner'@'localhost';
GRANT SELECT, INSERT ON private_school_db.requests TO 'school_cleaner'@'localhost';
DROP USER IF EXISTS 'school_secretary'@'localhost';
DROP USER IF EXISTS 'school_admin'@'localhost';

CREATE USER 'school_secretary'@'localhost' IDENTIFIED BY 'Sec_Str0ngPass!2026';
GRANT SELECT ON private_school_db.classes TO 'school_secretary'@'localhost';
GRANT SELECT ON private_school_db.announcements TO 'school_secretary'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.students TO 'school_secretary'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.enrollments TO 'school_secretary'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.student_documents TO 'school_secretary'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.academic_years TO 'school_secretary'@'localhost';
GRANT SELECT, INSERT ON private_school_db.requests TO 'school_secretary'@'localhost';

CREATE USER 'school_admin'@'localhost' IDENTIFIED BY 'Adm_Str0ngPass!2026';
GRANT SELECT ON private_school_db.students TO 'school_admin'@'localhost';
GRANT SELECT ON private_school_db.enrollments TO 'school_admin'@'localhost';
GRANT SELECT ON private_school_db.announcements TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.employees TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.classes TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.subjects TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.employee_subjects TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.rooms TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON private_school_db.timetable TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.requests TO 'school_admin'@'localhost';
GRANT SELECT, INSERT, UPDATE ON private_school_db.cleaning_tasks TO 'school_admin'@'localhost';
FLUSH PRIVILEGES;

-- ============================================================
-- 6. ТЕСТУВАННЯ ОБМЕЖЕНЬ ПРИВІЛЕЇВ (ДЛЯ РОЗДІЛУ 4.4 / 4.5 ЗАПИСКИ)
-- ============================================================
-- Якщо підключитися під обліковим записом 'school_cleaner'@'localhost' і виконати:
--   SELECT * FROM private_school_db.payroll;
--   або
--   DELETE FROM private_school_db.students WHERE id = 1;
-- СУБД поверне помилку доступу:
--   ERROR 1142 (42000): SELECT command denied to user 'school_cleaner'@'localhost' for table 'payroll'
--   ERROR 1142 (42000): DELETE command denied to user 'school_cleaner'@'localhost' for table 'students'
