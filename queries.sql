CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role VARCHAR(20) NOT NULL DEFAULT 'attendee' CHECK (role IN ('attendee', 'organizer')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE events (
    id SERIAL PRIMARY KEY,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    category VARCHAR(50) NOT NULL,
    event_date TIMESTAMPTZ NOT NULL,
    location VARCHAR(200) NOT NULL,
    total_seats INT NOT NULL CHECK (total_seats > 0),
    available_seats INT NOT NULL,
    price DECIMAL(10,2) NOT NULL CHECK (price >= 0),
    organizer_id INT NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (available_seats BETWEEN 0 AND total_seats)
);

CREATE TABLE bookings(
  id SERIAL PRIMARY KEY,
  event_id INT NOT NULL REFERENCES events(id) ON DELETE RESTRICT,
  attendee_id INT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  tickets_booked INT NOT NULL CHECK (tickets_booked >= 1),
  total_price DECIMAL(10,2) NOT NULL CHECK (total_price >= 0),
  status VARCHAR(20) NOT NULL DEFAULT 'confirmed' CHECK (status IN ('confirmed', 'cancelled')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE FUNCTION set_updated_at() RETURNS trigger 
LANGUAGE plpgsql AS 
$$
BEGIN 
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_users_updated_at
BEFORE UPDATE ON users
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_events_updated_at
BEFORE UPDATE ON events
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_bookings_updated_at
BEFORE UPDATE ON bookings
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();

CREATE FUNCTION events_init_seats() RETURNS trigger
LANGUAGE plpgsql AS 
$$
BEGIN
    NEW.available_seats := NEW.total_seats;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_events_init_seats BEFORE INSERT ON events
FOR EACH ROW EXECUTE FUNCTION events_init_seats();

CREATE FUNCTION bookings_before_insert() RETURNS trigger
LANGUAGE plpgsql AS 
$$
DECLARE
    ev events%ROWTYPE;
BEGIN
    SELECT * INTO ev FROM events WHERE id = NEW.event_id FOR UPDATE;

    IF ev.organizer_id = NEW.attendee_id THEN
        RAISE EXCEPTION 'An organizer cannot book their own event';
    END IF;

    NEW.total_price := NEW.tickets_booked * ev.price;

    IF NEW.status = 'confirmed' THEN
        IF ev.available_seats < NEW.tickets_booked THEN
            RAISE EXCEPTION 'Not enough seats: % available, % requested',
                ev.available_seats, NEW.tickets_booked;
        END IF;
        UPDATE events
           SET available_seats = available_seats - NEW.tickets_booked
         WHERE id = NEW.event_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_bookings_before_insert BEFORE INSERT ON bookings
FOR EACH ROW EXECUTE FUNCTION bookings_before_insert();

CREATE FUNCTION bookings_before_update() RETURNS trigger
LANGUAGE plpgsql AS 
$$
BEGIN
    IF OLD.status = 'cancelled' AND NEW.status = 'confirmed' THEN
        RAISE EXCEPTION 'A cancelled booking cannot be confirmed again';
    END IF;
    IF OLD.status = 'confirmed' AND NEW.status = 'cancelled' THEN
        UPDATE events
           SET available_seats = available_seats + OLD.tickets_booked
         WHERE id = OLD.event_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_bookings_before_update BEFORE UPDATE ON bookings
FOR EACH ROW EXECUTE FUNCTION bookings_before_update();


-- 1. Users 
INSERT INTO users (name, email, password_hash, role) VALUES
  ('Rahim Uddin', 'rahim@eventhive.test', 'hash_1', 'organizer'),
  ('Karim Hasan', 'karim@eventhive.test', 'hash_2', 'organizer'),
  ('Nusrat Jahan', 'nusrat@eventhive.test', 'hash_3', 'attendee'),
  ('Tanvir Ahmed', 'tanvir@eventhive.test', 'hash_4', 'attendee');

-- 2. Events 
INSERT INTO events (title, description, category, event_date, location, total_seats, available_seats, price, organizer_id) VALUES
  ('Dhaka Tech Summit', 'Annual developer summit', 'tech', '2027-02-10 10:00:00+06', 'Dhaka', 50, 0, 500.00, 1),
  ('AI Hands-On Lab', 'Practical ML workshop', 'tech', '2027-02-01 09:00:00+06', 'Rajshahi', 30, 0, 300.00, 1),
  ('Indie Music Night', 'Live acoustic session', 'music', '2027-03-05 18:00:00+06', 'Chattogram', 100, 0, 800.00, 2),
  ('Startup Pitch Day', 'Seed stage demos', 'business', '2027-02-20 14:00:00+06', 'Dhaka', 40, 0, 200.00, 2);

-- 3. Bookings 
INSERT INTO bookings (event_id, attendee_id, tickets_booked, total_price, status) VALUES
  (1, 3, 2, 0, 'confirmed'),
  (1, 4, 1, 0, 'confirmed'),
  (1, 2, 2, 0, 'confirmed'),
  (2, 3, 1, 0, 'cancelled');

-- Query 1: Booking history
SELECT
  b.id AS booking_id,
  u.name AS attendee_name,
  e.id AS event_id,
  e.title AS event_title,
  b.tickets_booked,
  b.total_price,
  b.status
FROM bookings AS b
INNER JOIN users AS u ON b.attendee_id = u.id
INNER JOIN events AS e ON b.event_id = e.id
ORDER BY b.id ASC;

-- Query 2: Events with no booking history
SELECT
  e.id AS event_id,
  e.title,
  e.category
FROM events AS e
WHERE NOT EXISTS (
  SELECT 1
  FROM bookings AS b
  WHERE b.event_id = e.id
)
ORDER BY e.id ASC;

-- Query 3: Available tech events
SELECT 
  id AS event_id,
  title,
  available_seats,
  price
FROM events
WHERE category = 'tech' AND available_seats >= 1 
  AND event_date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'
ORDER BY event_date ASC, id ASC;

-- Query 4: Ticket sales and revenue
SELECT
  e.id AS event_id,
  e.title,
  COUNT(b.id) AS confirmed_bookings,
  SUM(b.tickets_booked) AS tickets_sold,
  SUM(b.total_price) AS revenue
FROM events AS e
INNER JOIN bookings AS b ON b.event_id = e.id
WHERE b.status = 'confirmed'
GROUP BY e.id, e.title
HAVING COUNT(b.id) > 2
ORDER BY revenue DESC, e.id ASC;