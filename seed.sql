ALTER TABLE events   DISABLE TRIGGER trg_events_init_seats;
ALTER TABLE bookings DISABLE TRIGGER trg_bookings_before_insert;
-- 1. Users 
INSERT INTO users (id, name, email, password_hash, role) VALUES
  (1, 'Farah Ahmed', 'farah@example.com', 'hash_1', 'organizer'),
  (2, 'Sami Khan',   'sami@example.com',  'hash_2', 'organizer'),
  (3, 'Nadia Islam', 'nadia@example.com', 'hash_3', 'attendee'),
  (4, 'Arif Rahman', 'arif@example.com',  'hash_4', 'attendee'),
  (5, 'Jui Roy',     'jui@example.com',   'hash_5', 'attendee');

-- 2. Events 
INSERT INTO events (id, title, description, category, event_date, location,
                    total_seats, available_seats, price, organizer_id) VALUES
  (101, 'SQL Bootcamp',  'Hands-on SQL training', 'tech',     '2027-02-12 10:00:00+06', 'Dhaka',      12,  6, 500.00, 1),
  (102, 'Acoustic Night','Live acoustic music',   'music',    '2027-02-08 18:00:00+06', 'Dhaka',      10,  5, 800.00, 2),
  (103, 'Git Workshop',  'Git basics',            'tech',     '2027-02-01 09:00:00+06', 'Online',     20, 20,   0.00, 1),
  (104, 'SQL Bootcamp',  'Second SQL batch',      'tech',     '2027-02-20 10:00:00+06', 'Chattogram',  6,  0, 350.00, 2),
  (105, 'Design Lab',    'Design workshop',       'workshop', '2027-02-18 15:00:00+06', 'Khulna',     25, 25, 350.00, 1),
  (106, 'Cloud Basics',  'Intro to cloud',        'tech',     '2027-01-31 14:00:00+06', 'Online',     15, 15, 250.00, 2),
  (107, 'Photo Walk',    'Street photography',    'workshop', '2027-02-14 08:00:00+06', 'Sylhet',     10,  5, 600.00, 2);

-- 3. Bookings 
INSERT INTO bookings (id, event_id, attendee_id, tickets_booked, total_price, status) VALUES
  (1,  101, 3, 2, 1000.00, 'confirmed'),
  (2,  102, 4, 4, 3200.00, 'confirmed'),
  (3,  101, 2, 1,  500.00, 'confirmed'),
  (4,  104, 3, 1,  300.00, 'confirmed'),
  (5,  102, 3, 1,  800.00, 'cancelled'),
  (6,  101, 5, 3, 1500.00, 'confirmed'),
  (7,  104, 4, 2,  600.00, 'confirmed'),
  (8,  102, 1, 1,  800.00, 'confirmed'),
  (9,  104, 5, 1,  350.00, 'confirmed'),
  (10, 106, 4, 2,  500.00, 'cancelled'),
  (11, 104, 3, 2,  700.00, 'confirmed'),
  (12, 101, 4, 2, 1000.00, 'cancelled'),
  (13, 107, 3, 2, 1200.00, 'confirmed'),
  (14, 107, 5, 2, 1200.00, 'confirmed'),
  (15, 107, 1, 1,  600.00, 'confirmed');

ALTER TABLE events   ENABLE TRIGGER trg_events_init_seats;
ALTER TABLE bookings ENABLE TRIGGER trg_bookings_before_insert;

SELECT setval(pg_get_serial_sequence('users',    'id'), (SELECT MAX(id) FROM users));
SELECT setval(pg_get_serial_sequence('events',   'id'), (SELECT MAX(id) FROM events));
SELECT setval(pg_get_serial_sequence('bookings', 'id'), (SELECT MAX(id) FROM bookings));