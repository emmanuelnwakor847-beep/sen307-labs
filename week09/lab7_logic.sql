-- ============================================
-- VUA-SEN307 Lab 7: Views, Stored Procedures and Triggers
-- Name: Nwakor Chukwunweike Emmanuel
-- Matric: VUG/SEN/24/11233
-- Run statement by statement: the calls marked "rejected" are meant to fail.
-- ============================================
USE sen307_vug_sen_24_11233;

-- STEP 1: the view, the procedure and the trigger

-- Part 1: a view
CREATE OR REPLACE VIEW student_course_summary AS
SELECT s.student_id, s.matric_no, s.full_name,
       COUNT(e.course_id) AS total_courses
FROM Student s
LEFT JOIN Enrolment e ON s.student_id = e.student_id
GROUP BY s.student_id, s.matric_no, s.full_name;

SELECT * FROM student_course_summary ORDER BY total_courses DESC;

-- Your turn: students with 3 or more courses
SELECT * FROM student_course_summary
WHERE total_courses >= 3
ORDER BY total_courses DESC, full_name;

-- Why a view is better than copying the JOIN into every query:
-- the JOIN and GROUP BY are written once and reused by name, so queries are
-- shorter, everyone gets the same counting logic, and a fix is made in one
-- place. The view stores no data, so its results are always current.

-- Part 2: a stored procedure
DROP PROCEDURE IF EXISTS enroll_student;

DELIMITER //
CREATE PROCEDURE enroll_student(IN p_student_id INT, IN p_course_id INT)
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM Enrolment
    WHERE student_id = p_student_id AND course_id = p_course_id
  ) THEN
    INSERT INTO Enrolment (student_id, course_id) VALUES (p_student_id, p_course_id);
    SELECT 'Enrolment successful' AS message;
  ELSE
    SELECT 'Student is already registered for this course' AS message;
  END IF;
END //
DELIMITER ;

-- Part 3: a trigger (maximum of 40 students per course per session)
DROP TRIGGER IF EXISTS trg_enrolment_capacity;

DELIMITER //
CREATE TRIGGER trg_enrolment_capacity
BEFORE INSERT ON Enrolment
FOR EACH ROW
BEGIN
  DECLARE current_count INT;

  SELECT COUNT(*) INTO current_count
  FROM Enrolment
  WHERE course_id = NEW.course_id
    AND academic_session = NEW.academic_session;

  IF current_count >= 40 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Enrolment rejected: course has reached its maximum capacity of 40 students';
  END IF;
END //
DELIMITER ;

-- STEP 2: valid call (expected: Enrolment successful)
SELECT student_id, matric_no, full_name, total_courses
FROM student_course_summary WHERE student_id = 19;
CALL enroll_student(19, 2);
SELECT student_id, matric_no, full_name, total_courses
FROM student_course_summary WHERE student_id = 19;

-- STEP 3: duplicate call, rejected (expected: already registered)
CALL enroll_student(19, 2);

-- STEP 4: Part 4, create 40 temporary students and fill course 3 to exactly 40
SET SESSION cte_max_recursion_depth = 1000;
INSERT INTO Student (matric_no, full_name)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 40)
SELECT CONCAT('CAP', LPAD(n, 4, '0')), CONCAT('Capacity Test ', n) FROM seq;

SET @needed = 40 - (SELECT COUNT(*) FROM Enrolment WHERE course_id = 3);
PREPARE fill FROM
  'INSERT INTO Enrolment (student_id, course_id)
   SELECT student_id, 3 FROM Student
   WHERE matric_no LIKE ''CAP%'' ORDER BY student_id LIMIT ?';
EXECUTE fill USING @needed;
DEALLOCATE PREPARE fill;

-- STEP 5: the 41st enrolment, rejected by the trigger (expected: Error 1644)
SELECT COUNT(*) AS students_in_course_3 FROM Enrolment WHERE course_id = 3;
CALL enroll_student((SELECT student_id FROM Student WHERE matric_no = 'CAP0040'), 3);

-- STEP 6: remove the temporary CAP data and confirm
SET SQL_SAFE_UPDATES = 0;
DELETE FROM Enrolment
WHERE student_id IN (SELECT student_id FROM Student WHERE matric_no LIKE 'CAP%');
DELETE FROM Student WHERE matric_no LIKE 'CAP%';
SET SQL_SAFE_UPDATES = 1;

SELECT COUNT(*) AS cap_students_left FROM Student WHERE matric_no LIKE 'CAP%';
SELECT COUNT(*) AS students_in_course_3 FROM Enrolment WHERE course_id = 3;
