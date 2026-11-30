-- The sex replaces the title: the app deduces « Président » or « Présidente »
-- from it. See ADR 0031.
ALTER TABLE candidates ADD COLUMN sex TEXT CHECK (sex IN ('F', 'M'));

UPDATE candidates SET sex = CASE title WHEN 'Présidente' THEN 'F' ELSE 'M' END;

ALTER TABLE candidates ALTER COLUMN sex SET NOT NULL;
ALTER TABLE candidates DROP COLUMN title;
