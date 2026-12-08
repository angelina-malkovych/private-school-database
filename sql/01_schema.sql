-- ============================================================
-- Розрахункова робота з дисципліни «Бази даних»
-- Тема: Внутрішня інформаційна система приватної школи
-- СУБД: MySQL 8.4 LTS
-- Скрипт: 01_schema.sql
--
-- Скрипт створює базу даних і 24 таблиці.
-- Усі таблиці використовують InnoDB та кодування utf8mb4.
-- ============================================================
DROP DATABASE IF EXISTS private_school_db;

CREATE DATABASE IF NOT EXISTS private_school_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE private_school_db;

-- ============================================================
-- 1. ДОВІДНИКИ ТА ОСНОВНІ ДАНІ
-- ============================================================

-- 1. Ролі працівників
CREATE TABLE employee_roles (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    role_name VARCHAR(50) NOT NULL UNIQUE
) ENGINE = InnoDB;

-- 2. Працівники
CREATE TABLE employees (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    education VARCHAR(255),
    birth_date DATE,
    phone VARCHAR(20),
    role_id INT UNSIGNED NOT NULL,
    hire_date DATE,
    salary_rate DECIMAL(5,2),
    workload DECIMAL(5,2),
    medical_exam_until DATE,
    address VARCHAR(255),
    employment_status ENUM('Працює', 'Звільнений')
        NOT NULL DEFAULT 'Працює',

    CONSTRAINT fk_employees_role
        FOREIGN KEY (role_id) REFERENCES employee_roles(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_employees_salary_rate
        CHECK (salary_rate IS NULL OR salary_rate >= 0),

    CONSTRAINT chk_employees_workload
        CHECK (workload IS NULL OR workload >= 0)
) ENGINE = InnoDB;

-- 3. Учні
CREATE TABLE students (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    birth_date DATE,
    guardian_name VARCHAR(150),
    guardian_phone VARCHAR(20),
    contract_number VARCHAR(50) UNIQUE,
    medical_group VARCHAR(50),
    address VARCHAR(255),
    student_status ENUM('Навчається', 'Відрахований', 'Випускник')
        NOT NULL DEFAULT 'Навчається'
) ENGINE = InnoDB;

-- 4. Навчальні роки
CREATE TABLE academic_years (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    year_name VARCHAR(20) NOT NULL UNIQUE,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,

    CONSTRAINT chk_academic_year_dates
        CHECK (end_date > start_date)
) ENGINE = InnoDB;

-- 5. Класи
CREATE TABLE classes (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    class_name VARCHAR(10) NOT NULL,
    academic_year_id INT UNSIGNED NOT NULL,
    class_teacher_id INT UNSIGNED,

    CONSTRAINT uq_classes_year_name
        UNIQUE (academic_year_id, class_name),

    CONSTRAINT fk_classes_academic_year
        FOREIGN KEY (academic_year_id) REFERENCES academic_years(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_classes_class_teacher
        FOREIGN KEY (class_teacher_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE SET NULL
) ENGINE = InnoDB;

-- 6. Зарахування учнів до класів
CREATE TABLE enrollments (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id INT UNSIGNED NOT NULL,
    class_id INT UNSIGNED NOT NULL,
    enrollment_date DATE NOT NULL,
    end_date DATE,
    enrollment_status ENUM('Активне', 'Завершене', 'Скасоване')
        NOT NULL DEFAULT 'Активне',

    CONSTRAINT fk_enrollments_student
        FOREIGN KEY (student_id) REFERENCES students(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_enrollments_class
        FOREIGN KEY (class_id) REFERENCES classes(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_enrollments_dates
        CHECK (end_date IS NULL OR end_date >= enrollment_date),

    INDEX idx_enrollments_student_status (student_id, enrollment_status),
    INDEX idx_enrollments_class (class_id)
) ENGINE = InnoDB;

-- 7. Навчальні предмети
CREATE TABLE subjects (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    subject_name VARCHAR(100) NOT NULL UNIQUE,
    subject_status ENUM('Активний', 'Неактивний')
        NOT NULL DEFAULT 'Активний'
) ENGINE = InnoDB;

-- 8. Предмети, які викладають працівники
-- Зв'язок M:N між employees та subjects.
CREATE TABLE employee_subjects (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    employee_id INT UNSIGNED NOT NULL,
    subject_id INT UNSIGNED NOT NULL,

    CONSTRAINT uq_employee_subject
        UNIQUE (employee_id, subject_id),

    CONSTRAINT fk_employee_subjects_employee
        FOREIGN KEY (employee_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE CASCADE,

    CONSTRAINT fk_employee_subjects_subject
        FOREIGN KEY (subject_id) REFERENCES subjects(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
) ENGINE = InnoDB;

-- 9. Кабінети та приміщення
CREATE TABLE rooms (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    room_number VARCHAR(20) NOT NULL UNIQUE,
    room_type ENUM(
        'Навчальний',
        'Спільна зона/Коридор',
        'Спортивна зала',
        'Лабораторія/Спецкабінет',
        'Адміністративно-службовий',
        'Актовий зал'
    ) NOT NULL,
    capacity INT UNSIGNED,
    room_status ENUM('Доступний', 'Недоступний')
        NOT NULL DEFAULT 'Доступний',

    CONSTRAINT chk_rooms_capacity
        CHECK (capacity IS NULL OR capacity > 0)
) ENGINE = InnoDB;

-- 10. Розклад
CREATE TABLE timetable (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    weekday ENUM(
        'Понеділок',
        'Вівторок',
        'Середа',
        'Четвер',
        'П’ятниця'
    ) NOT NULL,
    lesson_number TINYINT UNSIGNED NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    class_id INT UNSIGNED NOT NULL,
    subject_id INT UNSIGNED NOT NULL,
    teacher_id INT UNSIGNED NOT NULL,
    room_id INT UNSIGNED NOT NULL,

    CONSTRAINT fk_timetable_class
        FOREIGN KEY (class_id) REFERENCES classes(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_timetable_subject
        FOREIGN KEY (subject_id) REFERENCES subjects(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_timetable_teacher
        FOREIGN KEY (teacher_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_timetable_room
        FOREIGN KEY (room_id) REFERENCES rooms(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_timetable_lesson_number
        CHECK (lesson_number > 0),

    CONSTRAINT chk_timetable_time
        CHECK (end_time > start_time),

    CONSTRAINT uq_timetable_class_slot
        UNIQUE (class_id, weekday, lesson_number),

    INDEX idx_timetable_teacher_day (teacher_id, weekday),
    INDEX idx_timetable_room_day (room_id, weekday)
) ENGINE = InnoDB;

-- 11. Уроки, сформовані на основі розкладу
-- Поля class_id, subject_id, teacher_id, room_id, start_time та
-- end_time зберігають стан розкладу на момент створення уроку.
CREATE TABLE lessons (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    timetable_id INT UNSIGNED NOT NULL,
    lesson_date DATE NOT NULL,
    class_id INT UNSIGNED NOT NULL,
    subject_id INT UNSIGNED NOT NULL,
    teacher_id INT UNSIGNED NOT NULL,
    room_id INT UNSIGNED NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    topic VARCHAR(255),
    lesson_status ENUM('Заплановано', 'Проведено', 'Скасовано')
        NOT NULL DEFAULT 'Заплановано',
    note TEXT,

    CONSTRAINT fk_lessons_timetable
        FOREIGN KEY (timetable_id) REFERENCES timetable(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_lessons_class
        FOREIGN KEY (class_id) REFERENCES classes(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_lessons_subject
        FOREIGN KEY (subject_id) REFERENCES subjects(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_lessons_teacher
        FOREIGN KEY (teacher_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_lessons_room
        FOREIGN KEY (room_id) REFERENCES rooms(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_lessons_time
        CHECK (end_time > start_time),

    CONSTRAINT uq_lessons_timetable_date
        UNIQUE (timetable_id, lesson_date),

    INDEX idx_lessons_date_class (lesson_date, class_id),
    INDEX idx_lessons_teacher_date (teacher_id, lesson_date)
) ENGINE = InnoDB;

-- 12. Оцінки
CREATE TABLE grades (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id INT UNSIGNED NOT NULL,
    subject_id INT UNSIGNED NOT NULL,
    teacher_id INT UNSIGNED NOT NULL,
    lesson_id INT UNSIGNED,
    grade_date DATE NOT NULL,
    score TINYINT UNSIGNED NOT NULL,
    grade_type VARCHAR(30) NOT NULL,
    comment TEXT,

    CONSTRAINT fk_grades_student
        FOREIGN KEY (student_id) REFERENCES students(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_grades_subject
        FOREIGN KEY (subject_id) REFERENCES subjects(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_grades_teacher
        FOREIGN KEY (teacher_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_grades_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(id)
        ON UPDATE CASCADE
        ON DELETE SET NULL,

    CONSTRAINT chk_grades_score
        CHECK (score BETWEEN 1 AND 12),

    INDEX idx_grades_student_date (student_id, grade_date),
    INDEX idx_grades_subject (subject_id)
) ENGINE = InnoDB;

-- 13. Відвідуваність
CREATE TABLE attendance (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    lesson_id INT UNSIGNED NOT NULL,
    student_id INT UNSIGNED NOT NULL,
    attendance_status ENUM(
        'Присутній',
        'Відсутній',
        'Поважна причина',
        'Запізнився'
    ) NOT NULL,
    note TEXT,

    CONSTRAINT fk_attendance_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_attendance_student
        FOREIGN KEY (student_id) REFERENCES students(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT uq_attendance_lesson_student
        UNIQUE (lesson_id, student_id)
) ENGINE = InnoDB;

-- 14. Домашні завдання
CREATE TABLE homework (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    lesson_id INT UNSIGNED NOT NULL,
    description TEXT NOT NULL,
    due_date DATE NOT NULL,

    CONSTRAINT fk_homework_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    INDEX idx_homework_due_date (due_date)
) ENGINE = InnoDB;

-- ============================================================
-- 2. ФІНАНСОВИЙ ОБЛІК
-- ============================================================

-- 15. Нарахування за навчання
CREATE TABLE tuition_charges (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id INT UNSIGNED NOT NULL,
    billing_month DATE NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    charge_status ENUM('Активне', 'Скасовано')
        NOT NULL DEFAULT 'Активне',

    CONSTRAINT fk_tuition_charges_student
        FOREIGN KEY (student_id) REFERENCES students(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT uq_tuition_student_month
        UNIQUE (student_id, billing_month),

    CONSTRAINT chk_tuition_amount
        CHECK (amount > 0),

    CONSTRAINT chk_tuition_billing_month
        CHECK (DAY(billing_month) = 1)
) ENGINE = InnoDB;

-- 16. Платежі за нарахуваннями
CREATE TABLE payments (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    charge_id INT UNSIGNED NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    payment_date DATE NOT NULL,
    payment_method ENUM('Готівка', 'Картка', 'На рахунок школи')
        NOT NULL,
    receipt_number VARCHAR(50),
    note TEXT,

    CONSTRAINT fk_payments_charge
        FOREIGN KEY (charge_id) REFERENCES tuition_charges(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_payments_amount
        CHECK (amount > 0),

    INDEX idx_payments_date (payment_date),
    INDEX idx_payments_charge (charge_id)
) ENGINE = InnoDB;

-- 17. Категорії витрат
CREATE TABLE expense_categories (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL UNIQUE
) ENGINE = InnoDB;

-- 18. Витрати школи
CREATE TABLE expenses (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    expense_date DATE NOT NULL,
    category_id INT UNSIGNED NOT NULL,
    description VARCHAR(255) NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    note TEXT,

    CONSTRAINT fk_expenses_category
        FOREIGN KEY (category_id) REFERENCES expense_categories(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_expenses_amount
        CHECK (amount > 0),

    INDEX idx_expenses_date (expense_date)
) ENGINE = InnoDB;

-- 19. Заробітна плата
CREATE TABLE payroll (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    employee_id INT UNSIGNED NOT NULL,
    payroll_month DATE NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    payment_status ENUM('Виплачено', 'Очікує')
        NOT NULL DEFAULT 'Очікує',

    CONSTRAINT fk_payroll_employee
        FOREIGN KEY (employee_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT uq_payroll_employee_month
        UNIQUE (employee_id, payroll_month),

    CONSTRAINT chk_payroll_amount
        CHECK (amount > 0),

    CONSTRAINT chk_payroll_month
        CHECK (DAY(payroll_month) = 1)
) ENGINE = InnoDB;

-- ============================================================
-- 3. ДОКУМЕНТИ, ОГОЛОШЕННЯ, ЗАЯВКИ ТА ПРИБИРАННЯ
-- ============================================================

-- 20. Документи учнів
CREATE TABLE student_documents (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id INT UNSIGNED NOT NULL,
    document_type ENUM(
        'Свідоцтво',
        'Медична довідка',
        'Договір про навчання',
        'Інше'
    ) NOT NULL,
    document_number VARCHAR(50),
    issue_date DATE,
    note TEXT,

    CONSTRAINT fk_student_documents_student
        FOREIGN KEY (student_id) REFERENCES students(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    INDEX idx_student_documents_student (student_id)
) ENGINE = InnoDB;

-- 21. Внутрішні документи школи
CREATE TABLE school_documents (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    document_type ENUM(
        'Наказ',
        'Положення',
        'Правила',
        'Програма',
        'План',
        'Звіт',
        'Протокол',
        'Договір',
        'Заява',
        'Інше'
    ) NOT NULL,
    document_number VARCHAR(50),
    title VARCHAR(255) NOT NULL,
    document_date DATE NOT NULL,
    content TEXT,
    document_status ENUM('Підписано', 'На погодженні', 'Чернетка')
        NOT NULL DEFAULT 'Чернетка',
    author_id INT UNSIGNED NOT NULL,

    CONSTRAINT fk_school_documents_author
        FOREIGN KEY (author_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    INDEX idx_school_documents_date (document_date),
    INDEX idx_school_documents_status (document_status)
) ENGINE = InnoDB;

-- 22. Внутрішні оголошення
CREATE TABLE announcements (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    content TEXT NOT NULL,
    announcement_date DATE NOT NULL,
    audience ENUM(
        'Усім працівникам',
        'Вчителям',
        'Адміністрації',
        'Бухгалтерії',
        'Технічному персоналу'
    ) NOT NULL,
    author_id INT UNSIGNED NOT NULL,

    CONSTRAINT fk_announcements_author
        FOREIGN KEY (author_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    INDEX idx_announcements_date (announcement_date)
) ENGINE = InnoDB;

-- 23. Заявки працівників
CREATE TABLE requests (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    requester_id INT UNSIGNED NOT NULL,
    request_date DATE NOT NULL,
    content TEXT NOT NULL,
    quantity INT UNSIGNED,
    comment TEXT,
    request_status ENUM('Очікує', 'Схвалено', 'Відхилено')
        NOT NULL DEFAULT 'Очікує',
    processed_by INT UNSIGNED,

    CONSTRAINT fk_requests_requester
        FOREIGN KEY (requester_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_requests_processor
        FOREIGN KEY (processed_by) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE SET NULL,

    INDEX idx_requests_status_date (request_status, request_date),
    INDEX idx_requests_requester (requester_id)
) ENGINE = InnoDB;

-- 24. Завдання з прибирання
CREATE TABLE cleaning_tasks (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    task_date DATE NOT NULL,
    room_id INT UNSIGNED NOT NULL,
    task_description VARCHAR(255) NOT NULL,
    cleaner_id INT UNSIGNED NOT NULL,
    task_status ENUM('Заплановано', 'У процесі', 'Виконано')
        NOT NULL DEFAULT 'Заплановано',
    comment TEXT,

    CONSTRAINT fk_cleaning_tasks_room
        FOREIGN KEY (room_id) REFERENCES rooms(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_cleaning_tasks_cleaner
        FOREIGN KEY (cleaner_id) REFERENCES employees(id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    INDEX idx_cleaning_tasks_date_status (task_date, task_status),
    INDEX idx_cleaning_tasks_cleaner (cleaner_id, task_date)
) ENGINE = InnoDB;

-- ============================================================
-- 4. ПОЧАТКОВЕ НАПОВНЕННЯ ДОВІДНИКІВ
-- ============================================================

INSERT INTO employee_roles (role_name) VALUES
    ('Директор'),
    ('Секретар'),
    ('Вчитель'),
    ('Адміністратор'),
    ('Бухгалтер'),
    ('Прибиральник');

INSERT INTO expense_categories (category_name) VALUES
    ('Комунальні послуги'),
    ('Ремонт'),
    ('Обладнання та канцтовари'),
    ('Інше');

USE private_school_db;
SHOW TABLES;
