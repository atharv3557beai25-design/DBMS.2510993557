-- UNIVERSITY LIBRARY MANAGEMENT SYSTEM
-- MySQL script extracted from the supplied Phase 1–4 project PDFs.
-- Target: MySQL 8.0 / InnoDB.
-- Run in order: database/schema, sample data, then stored programs.
-- Review the schema and sample data before running on a database with existing records.


-- ============================================================
-- DATABASE AND TABLE STRUCTURE
-- ============================================================
CREATE DATABASE IF NOT EXISTS university_library;
USE university_library;
CREATE TABLE Department (
  Dept_ID INT AUTO_INCREMENT PRIMARY KEY,
  Dept_Name VARCHAR(100) NOT NULL UNIQUE,
  Office_Location VARCHAR(100)
) ENGINE=InnoDB;
CREATE TABLE Member (
  Member_ID INT AUTO_INCREMENT PRIMARY KEY,
  Name VARCHAR(100) NOT NULL,
  Email VARCHAR(255) NOT NULL UNIQUE,
  Phone VARCHAR(20),
  Member_Status ENUM('Active','Inactive','Suspended') NOT NULL,
  Dept_ID INT NOT NULL,
  FOREIGN KEY (Dept_ID) REFERENCES Department(Dept_ID)
) ENGINE=InnoDB;
CREATE TABLE Publisher (
  Publisher_ID INT AUTO_INCREMENT PRIMARY KEY,
  Publisher_Name VARCHAR(150) NOT NULL UNIQUE,
  Contact_Email VARCHAR(255)
) ENGINE=InnoDB;
CREATE TABLE Staff (
  Staff_ID INT AUTO_INCREMENT PRIMARY KEY,
  Name VARCHAR(100) NOT NULL,
  Email VARCHAR(255) NOT NULL UNIQUE,
  Staff_Role VARCHAR(50) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE Book (
  Book_ID INT AUTO_INCREMENT PRIMARY KEY,
  ISBN VARCHAR(17) NOT NULL UNIQUE,
  Title VARCHAR(250) NOT NULL,
  Subject VARCHAR(100),
  Publication_Year SMALLINT,
  Publisher_ID INT NOT NULL,
  FOREIGN KEY (Publisher_ID) REFERENCES Publisher(Publisher_ID)
) ENGINE=InnoDB;
CREATE TABLE Borrow_Transaction (
  Transaction_ID INT AUTO_INCREMENT PRIMARY KEY,
  Member_ID INT NOT NULL,
  Book_ID INT NOT NULL,
  Staff_ID INT NOT NULL,
  Borrow_Date DATE NOT NULL,
  Due_Date DATE NOT NULL,
  Return_Date DATE NULL,
  CHECK (Due_Date >= Borrow_Date),
  CHECK (Return_Date IS NULL OR Return_Date >= Borrow_Date),
  FOREIGN KEY (Member_ID) REFERENCES Member(Member_ID),
  FOREIGN KEY (Book_ID) REFERENCES Book(Book_ID),
  FOREIGN KEY (Staff_ID) REFERENCES Staff(Staff_ID)
) ENGINE=InnoDB;
CREATE TABLE Fine (
  Fine_ID INT AUTO_INCREMENT PRIMARY KEY,
  Transaction_ID INT NOT NULL UNIQUE,
  Fine_Amount DECIMAL(8,2) NOT NULL CHECK (Fine_Amount >= 0),
  Status ENUM('Unpaid','Paid','Waived') NOT NULL,
  Date_Issued DATE NOT NULL,
  FOREIGN KEY (Transaction_ID)
    REFERENCES Borrow_Transaction(Transaction_ID)
) ENGINE=InnoDB;
CREATE TABLE Reservation (
  Reservation_ID INT AUTO_INCREMENT PRIMARY KEY,
  Member_ID INT NOT NULL,
  Book_ID INT NOT NULL,
  Reservation_Date DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  Queue_Position INT NOT NULL CHECK (Queue_Position > 0),
  Reservation_Status ENUM('Waiting','Fulfilled','Cancelled') NOT NULL,
  FOREIGN KEY (Member_ID) REFERENCES Member(Member_ID),
  FOREIGN KEY (Book_ID) REFERENCES Book(Book_ID),
  UNIQUE (Book_ID, Queue_Position)
) ENGINE=InnoDB;
CREATE INDEX IDX_Borrow_Member ON Borrow_Transaction(Member_ID);
CREATE INDEX IDX_Borrow_Book_Return
  ON Borrow_Transaction(Book_ID, Return_Date);
CREATE INDEX IDX_Reservation_Queue
  ON Reservation(Book_ID, Reservation_Status, Queue_Position);

-- ============================================================
-- SAMPLE DATA AND REPORT QUERIES
-- ============================================================
INSERT INTO Department (Dept_Name, Office_Location)
VALUES ('Computer Science', 'Block A'),
       ('Commerce', 'Block B');
INSERT INTO Publisher (Publisher_Name, Contact_Email)
VALUES ('North Star Academic', 'contact@northstar.example'),
       ('Campus Press', 'info@campuspress.example');
INSERT INTO Staff (Name, Email, Staff_Role)
VALUES ('Riya Sharma', 'riya.staff@example.edu', 'Librarian');
INSERT INTO Member (Name, Email, Phone, Member_Status, Dept_ID)
VALUES ('Aman Verma', 'aman.member@example.edu', '9000000001', 'Active', 1);
INSERT INTO Book (ISBN, Title, Subject, Publication_Year, Publisher_ID)
VALUES ('9780000000011', 'Database Fundamentals', 'Computing', 2022, 1),
       ('9780000000028', 'Introduction to Networks', 'Computing', 2021, 2);
INSERT INTO Borrow_Transaction
(Member_ID, Book_ID, Staff_ID, Borrow_Date, Due_Date, Return_Date)
VALUES (1, 1, 1, '2026-10-01', '2026-10-15', NULL);
SELECT b.Book_ID, b.Title, p.Publisher_Name
FROM Book b JOIN Publisher p ON b.Publisher_ID = p.Publisher_ID;
SELECT m.Name, b.Title, t.Borrow_Date, t.Due_Date
FROM Borrow_Transaction t
JOIN Member m ON t.Member_ID = m.Member_ID
JOIN Book b ON t.Book_ID = b.Book_ID
WHERE t.Return_Date IS NULL;
SELECT m.Name, b.Title, t.Due_Date
FROM Borrow_Transaction t
JOIN Member m ON t.Member_ID = m.Member_ID
JOIN Book b ON t.Book_ID = b.Book_ID
WHERE t.Return_Date IS NULL AND t.Due_Date < CURRENT_DATE;
SELECT f.Fine_ID, m.Name, f.Fine_Amount, f.Date_Issued
FROM Fine f JOIN Borrow_Transaction t ON f.Transaction_ID=t.Transaction_ID
JOIN Member m ON t.Member_ID=m.Member_ID
WHERE f.Status='Unpaid';
SELECT Book_ID, Member_ID, Queue_Position, Reservation_Date
FROM Reservation WHERE Reservation_Status='Waiting'
ORDER BY Book_ID, Queue_Position;

-- ============================================================
-- MYSQL PROGRAM 1
-- ============================================================
DELIMITER //
CREATE PROCEDURE sp_overdue_book_cursor()
BEGIN
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE v_open BOOLEAN DEFAULT FALSE;
  DECLARE v_transaction_id INT;
  DECLARE v_member_name VARCHAR(100);
  DECLARE v_book_title VARCHAR(250);
  DECLARE v_due_date DATE;
  DECLARE v_days_overdue INT;
  DECLARE cur_overdue CURSOR FOR
    SELECT t.Transaction_ID, m.Name, b.Title, t.Due_Date,
           DATEDIFF(CURRENT_DATE, t.Due_Date)
    FROM Borrow_Transaction t
    JOIN Member m ON m.Member_ID = t.Member_ID
    JOIN Book b ON b.Book_ID = t.Book_ID
    WHERE t.Return_Date IS NULL
      AND t.Due_Date < CURRENT_DATE
    ORDER BY t.Due_Date, t.Transaction_ID;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF v_open THEN
      CLOSE cur_overdue;
    END IF;
    DROP TEMPORARY TABLE IF EXISTS tmp_overdue_report;
    RESIGNAL;
  END;
  DROP TEMPORARY TABLE IF EXISTS tmp_overdue_report;
  CREATE TEMPORARY TABLE tmp_overdue_report (
    Transaction_ID INT,
    Member_Name VARCHAR(100),
    Book_Title VARCHAR(250),
    Due_Date DATE,
    Days_Overdue INT
  );
  OPEN cur_overdue;
  SET v_open = TRUE;
  read_loop: LOOP
    FETCH cur_overdue INTO v_transaction_id, v_member_name,
      v_book_title, v_due_date, v_days_overdue;
    IF v_done THEN
      LEAVE read_loop;
    END IF;
    INSERT INTO tmp_overdue_report
    VALUES (v_transaction_id, v_member_name, v_book_title,
            v_due_date, v_days_overdue);
  END LOOP;
  CLOSE cur_overdue;



--- PHASE 1 (includes technical appendix) | SOURCE PDF PAGE 6 ---

UNIVERSITY LIBRARY MANAGEMENT SYSTEM
MYSQL PROGRAMMING APPENDIX
DBMS  Academic implementation draft
Page 3
  SET v_open = FALSE;
  SELECT * FROM tmp_overdue_report
  ORDER BY Due_Date, Transaction_ID;
  DROP TEMPORARY TABLE tmp_overdue_report;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 2
-- ============================================================
DELIMITER //
CREATE PROCEDURE sp_reservation_queue_cursor(IN p_book_id INT)
BEGIN
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE v_open BOOLEAN DEFAULT FALSE;
  DECLARE v_reservation_id INT;
  DECLARE v_member_id INT;
  DECLARE v_reserved_at DATETIME;
  DECLARE v_queue_position INT;
  DECLARE cur_queue CURSOR FOR
    SELECT Reservation_ID, Member_ID, Reservation_Date, Queue_Position
    FROM Reservation
    WHERE Book_ID = p_book_id
      AND Reservation_Status = 'Waiting'
    ORDER BY Queue_Position, Reservation_Date, Reservation_ID;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN



--- PHASE 1 (includes technical appendix) | SOURCE PDF PAGE 7 ---

UNIVERSITY LIBRARY MANAGEMENT SYSTEM
MYSQL PROGRAMMING APPENDIX
DBMS  Academic implementation draft
Page 4
    IF v_open THEN
      CLOSE cur_queue;
    END IF;
    DROP TEMPORARY TABLE IF EXISTS tmp_reservation_queue;
    RESIGNAL;
  END;
  DROP TEMPORARY TABLE IF EXISTS tmp_reservation_queue;
  CREATE TEMPORARY TABLE tmp_reservation_queue (
    Reservation_ID INT,
    Member_ID INT,
    Reservation_Date DATETIME,
    Queue_Position INT
  );
  OPEN cur_queue;
  SET v_open = TRUE;
  queue_loop: LOOP
    FETCH cur_queue INTO v_reservation_id, v_member_id,
      v_reserved_at, v_queue_position;
    IF v_done THEN
      LEAVE queue_loop;
    END IF;
    INSERT INTO tmp_reservation_queue
    VALUES (v_reservation_id, v_member_id, v_reserved_at,
            v_queue_position);
  END LOOP;
  CLOSE cur_queue;
  SET v_open = FALSE;
  SELECT * FROM tmp_reservation_queue
  ORDER BY Queue_Position, Reservation_Date, Reservation_ID;
  DROP TEMPORARY TABLE tmp_reservation_queue;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 3
-- ============================================================
DELIMITER //
CREATE PROCEDURE sp_issue_book(
  IN p_member_id INT,
  IN p_book_id INT,
  IN p_staff_id INT,
  IN p_due_date DATE,
  OUT p_transaction_id INT
)
BEGIN
  DECLARE v_member_status VARCHAR(20);
  DECLARE v_exists INT DEFAULT 0;
  DECLARE v_active_loans INT DEFAULT 0;
  DECLARE v_book_active INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;
  SET p_transaction_id = NULL;
  START TRANSACTION;
  SELECT COUNT(*) INTO v_exists
  FROM Member WHERE Member_ID = p_member_id FOR UPDATE;
  IF v_exists = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Member does not exist';
  END IF;
  SELECT Member_Status INTO v_member_status
  FROM Member WHERE Member_ID = p_member_id FOR UPDATE;
  IF v_member_status <> 'Active' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Only active members can borrow books';
  END IF;
  SELECT COUNT(*) INTO v_exists
  FROM Book WHERE Book_ID = p_book_id FOR UPDATE;
  IF v_exists = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Book does not exist';
  END IF;
  SELECT COUNT(*) INTO v_exists
  FROM Staff WHERE Staff_ID = p_staff_id;
  IF v_exists = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Staff member does not exist';
  END IF;
  IF p_due_date IS NULL OR p_due_date < CURRENT_DATE THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Due date must be today or a future date';
  END IF;
  SELECT COUNT(*) INTO v_active_loans
  FROM Borrow_Transaction
  WHERE Member_ID = p_member_id AND Return_Date IS NULL;
  IF v_active_loans >= 5 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Member already has five active loans';
  END IF;
  SELECT COUNT(*) INTO v_book_active
  FROM Borrow_Transaction



--- PHASE 1 (includes technical appendix) | SOURCE PDF PAGE 9 ---

UNIVERSITY LIBRARY MANAGEMENT SYSTEM
MYSQL PROGRAMMING APPENDIX
DBMS  Academic implementation draft
Page 6
  WHERE Book_ID = p_book_id AND Return_Date IS NULL;
  IF v_book_active > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Book is already issued to another member';
  END IF;
  INSERT INTO Borrow_Transaction
    (Member_ID, Book_ID, Staff_ID, Borrow_Date, Due_Date, Return_Date)
  VALUES
    (p_member_id, p_book_id, p_staff_id, CURRENT_DATE, p_due_date, NULL);
  SET p_transaction_id = LAST_INSERT_ID();
  COMMIT;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 4
-- ============================================================
DELIMITER //
CREATE PROCEDURE sp_return_book(
  IN p_transaction_id INT,
  IN p_return_date DATE
)
BEGIN
  DECLARE v_exists INT DEFAULT 0;
  DECLARE v_current_return DATE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION



--- PHASE 1 (includes technical appendix) | SOURCE PDF PAGE 10 ---

UNIVERSITY LIBRARY MANAGEMENT SYSTEM
MYSQL PROGRAMMING APPENDIX
DBMS  Academic implementation draft
Page 7
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;
  START TRANSACTION;
  SELECT COUNT(*) INTO v_exists
  FROM Borrow_Transaction
  WHERE Transaction_ID = p_transaction_id
  FOR UPDATE;
  IF v_exists = 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Borrowing transaction does not exist';
  END IF;
  SELECT Return_Date INTO v_current_return
  FROM Borrow_Transaction
  WHERE Transaction_ID = p_transaction_id
  FOR UPDATE;
  IF v_current_return IS NOT NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'This book has already been returned';
  END IF;
  IF p_return_date IS NULL OR p_return_date < CURRENT_DATE THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Return date must not be in the past';
  END IF;
  UPDATE Borrow_Transaction
  SET Return_Date = p_return_date
  WHERE Transaction_ID = p_transaction_id;
  COMMIT;
  SELECT Transaction_ID, Return_Date
  FROM Borrow_Transaction
  WHERE Transaction_ID = p_transaction_id;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 5
-- ============================================================
DELIMITER //
CREATE FUNCTION fn_overdue_fine(
  p_transaction_id INT,
  p_as_of_date DATE
)
RETURNS DECIMAL(8,2)
READS SQL DATA
BEGIN
  DECLARE v_due_date DATE;
  DECLARE v_return_date DATE;
  DECLARE v_days INT DEFAULT 0;
  DECLARE v_found BOOLEAN DEFAULT TRUE;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_found = FALSE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN NULL;
  SELECT Due_Date, Return_Date
    INTO v_due_date, v_return_date
  FROM Borrow_Transaction
  WHERE Transaction_ID = p_transaction_id;
  IF NOT v_found THEN
    RETURN NULL;
  END IF;
  IF p_as_of_date IS NULL THEN
    RETURN NULL;
  END IF;
  SET v_days = GREATEST(
    DATEDIFF(COALESCE(v_return_date, p_as_of_date), v_due_date), 0
  );
  RETURN v_days * 10.00;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 6
-- ============================================================
DELIMITER //
CREATE FUNCTION fn_member_active_loans(
  p_member_id INT
)
RETURNS INT
READS SQL DATA
BEGIN
  DECLARE v_count INT DEFAULT 0;
  DECLARE v_found INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN NULL;
  SELECT COUNT(*) INTO v_found
  FROM Member
  WHERE Member_ID = p_member_id;
  IF v_found = 0 THEN
    RETURN NULL;
  END IF;
  SELECT COUNT(*) INTO v_count
  FROM Borrow_Transaction
  WHERE Member_ID = p_member_id
    AND Return_Date IS NULL;
  RETURN v_count;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 7
-- ============================================================
DELIMITER //
CREATE TRIGGER trg_borrow_validate_before_insert
BEFORE INSERT ON Borrow_Transaction
FOR EACH ROW
BEGIN
  DECLARE v_member_status VARCHAR(20);
  DECLARE v_active_loans INT DEFAULT 0;
  DECLARE v_book_active INT DEFAULT 0;
  SELECT Member_Status INTO v_member_status
  FROM Member
  WHERE Member_ID = NEW.Member_ID;
  IF v_member_status <> 'Active' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Only active members can borrow books';
  END IF;
  SELECT COUNT(*) INTO v_active_loans
  FROM Borrow_Transaction
  WHERE Member_ID = NEW.Member_ID
    AND Return_Date IS NULL;
  IF v_active_loans >= 5 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Maximum of five active loans exceeded';
  END IF;
  SELECT COUNT(*) INTO v_book_active
  FROM Borrow_Transaction
  WHERE Book_ID = NEW.Book_ID
    AND Return_Date IS NULL;
  IF v_book_active > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Book already has an active loan';
  END IF;
END //
DELIMITER ;

-- ============================================================
-- MYSQL PROGRAM 8
-- ============================================================
DELIMITER //
CREATE TRIGGER trg_borrow_generate_fine_after_update
AFTER UPDATE ON Borrow_Transaction
FOR EACH ROW
BEGIN
  DECLARE v_overdue_days INT DEFAULT 0;
  DECLARE v_fine_amount DECIMAL(8,2) DEFAULT 0.00;
  IF OLD.Return_Date IS NULL
     AND NEW.Return_Date IS NOT NULL
     AND NEW.Return_Date > NEW.Due_Date THEN
    SET v_overdue_days = DATEDIFF(NEW.Return_Date, NEW.Due_Date);
    SET v_fine_amount = v_overdue_days * 10.00;
    INSERT INTO Fine
      (Transaction_ID, Fine_Amount, Status, Date_Issued)
    VALUES
      (NEW.Transaction_ID, v_fine_amount, 'Unpaid', NEW.Return_Date);
  END IF;
END //
DELIMITER ;
