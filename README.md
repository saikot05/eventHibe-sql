# EventHive Database Design & SQL Queries

## Project Overview
EventHive is a PostgreSQL database project for an event booking platform.
It stores users, events and bookings, and answers practical questions an organizer would ask, such as which events have never been booked, which tech events still have seats, and how much each popular event has earned.

The project covers relational design (primary keys, foreign keys, constraints, triggers) together with four core SQL query types: joins, existence checks, filtering and grouping.

---

## Repository Files

| File | Purpose |
|---|---|
| `README.md` | Project documentation (this file) |
| `schema.sql` | Tables, constraints, functions and triggers |
| `seed.sql` | Sample data from the assignment |
| `queries.sql` | The four required queries |

To recreate the database, run the files in this order on a fresh PostgreSQL database:

1. `schema.sql`
2. `seed.sql`
3. `queries.sql`

---

## Design Considerations
- The database has three tables: users, events and bookings.
- One user can book the same event more than once, so there is no unique constraint on `(event_id, attendee_id)`.
- Role and booking status use `CHECK` constraints instead of `ENUM` types, so the allowed values are easy to change later.
- A booking stores its own `total_price`, calculated as tickets multiplied by the event price at the time of booking. A later price change does not change old bookings.
- `available_seats` always stays between 0 and `total_seats` (table-level `CHECK`).
- A new event starts with all seats available (trigger on insert).
- A confirmed booking reduces available seats, and a booking is rejected when there are too few seats (trigger on insert).
- Cancelling a booking restores its seats and keeps the record in booking history (trigger on update). Cancelled bookings are excluded from sales and revenue in the reports.
- An organizer cannot book their own event. This rule compares data from two tables, so it is enforced by a trigger instead of a `CHECK`.
- A confirmed booking cannot change its `event_id` or `tickets_booked`, and a cancelled booking cannot be confirmed again. This keeps the seat count correct.
- Foreign keys use `ON DELETE RESTRICT`, so users and events with booking history cannot be deleted by accident.
- Passwords are stored as hashes, never as plain text.
- Money columns use `NUMERIC(10,2)` (two decimal places).
- Event time uses `TIMESTAMPTZ` so the time zone (Dhaka, +06) is kept.
- Every table has `created_at` and `updated_at`. Both fill in automatically, and a trigger refreshes `updated_at` on every update.
- `SERIAL` is used for the auto-generated `id` columns.
- SQL keywords are written in UPPERCASE and every table has a short alias to keep queries readable.

---

## Database Tables

### Users Table
Stores everyone who has an account.

Attributes:
- id (Primary Key, auto-generated)
- name (required)
- email (Unique, required)
- password_hash (required, hashed)
- role (attendee or organizer, default attendee)
- created_at, updated_at

---

### Events Table
Stores the events run by organizers.

Attributes:
- id (Primary Key, auto-generated)
- title (required, not unique because different events can share a title)
- description (required)
- category (required)
- event_date (required, date and time with time zone)
- location (required)
- total_seats (greater than 0)
- available_seats (between 0 and total_seats, starts equal to total_seats)
- price (0 or more, two decimal places)
- organizer_id (Foreign Key referencing Users)
- created_at, updated_at

---

### Bookings Table
Stores every booking. It links users and events.

Attributes:
- id (Primary Key, auto-generated)
- event_id (Foreign Key referencing Events)
- attendee_id (Foreign Key referencing Users)
- tickets_booked (at least 1)
- total_price (0 or more, fixed at booking time)
- status (confirmed or cancelled, default confirmed)
- created_at, updated_at

---

## Table Relationships

| Relationship | Forward | Reverse | Meaning |
|---|:---:|:---:|---|
| User organizes events | 1:N | N:1 | An organizer can run zero or more events. Each event has one organizer. |
| User makes bookings | 1:N | N:1 | A user can make zero or more bookings. Each booking belongs to one user. |
| Event receives bookings | 1:N | N:1 | An event can have zero or more bookings. Each booking is for one event. |
| Users ↔ Events (attendance) | M:N | M:N | A user can attend many events and an event can have many attendees. The bookings table sits in the middle and holds the extra data such as tickets, price and status. |

---

## Business Rules and How They Are Enforced

| Rule | Enforced by |
|---|---|
| Unique email | `UNIQUE` constraint |
| Role is attendee or organizer | `CHECK` constraint |
| Capacity above zero | `CHECK (total_seats > 0)` |
| Available seats between 0 and capacity | `CHECK (available_seats BETWEEN 0 AND total_seats)` |
| Price is zero or more | `CHECK (price >= 0)` |
| At least one ticket per booking | `CHECK (tickets_booked >= 1)` |
| Status is confirmed or cancelled | `CHECK` constraint |
| Event starts with all seats available | `BEFORE INSERT` trigger on events |
| Booking reduces seats, rejected if too few | `BEFORE INSERT` trigger on bookings |
| Booking total = tickets x price at booking time | `BEFORE INSERT` trigger on bookings |
| Organizer cannot book their own event | `BEFORE INSERT` trigger on bookings |
| Cancelling restores seats, keeps the record | `BEFORE UPDATE` trigger on bookings |
| `updated_at` refreshes on every change | `BEFORE UPDATE` trigger on all three tables |

---

## ERD
[EventHive ERD](https://drawsql.app/teams/saikot-islam/diagrams/eventhibe)

---

## Sample Data
`seed.sql` loads the assignment's sample dataset: 5 users, 7 events and 15 bookings.

The sample data is a historical snapshot. Seat counts and booking totals are already fixed in it (for example, event 104 changed its price after booking 7). Because of this, the insert triggers `trg_events_init_seats` and `trg_bookings_before_insert` are temporarily disabled while the data loads, then enabled again. The sequences are then moved past the largest id with `setval`, so new rows can be inserted without duplicate key errors.

---

## queries.sql Explanation

All four queries are in `queries.sql`, in order, each labelled with a comment.

---

### Query 1: Booking History (INNER JOIN)
Requirement:
Show every booking with the attendee's name and the event's title, including cancelled ones, ordered by booking ID.

Explanation:
The bookings table is joined to users through `attendee_id` and to events through `event_id`, both with `INNER JOIN`.
Foreign keys guarantee every booking has a valid user and event, so no booking is lost.
No status filter is used, so cancelled bookings appear with their original total.
`ORDER BY b.id` gives the required order. Result: 15 rows.

---

### Query 2: Events With No Booking History (NOT EXISTS)
Requirement:
Find events that have never received a booking.

Explanation:
For each event, the inner `SELECT` looks for any row in bookings that points to it.
`NOT EXISTS` keeps the event only when that search finds nothing.
The inner query does not filter by status, so an event with only cancelled bookings still has history and is not listed.
Result: events 103 and 105.

---

### Query 3: Available Tech Events (WHERE, AND, ORDER BY)
Requirement:
List tech events with at least one free seat that start on or after 1 February 2027, 09:00 Dhaka time.

Explanation:
Three conditions are joined with `AND`: the category is tech, `available_seats` is at least 1, and `event_date` is on or after the fixed cutoff `2027-02-01 09:00:00+06`.
The cutoff is written as a `TIMESTAMPTZ` literal with its offset, so the result does not depend on the date or the server time zone.
`>=` includes an event that starts exactly at the cutoff.
The result is sorted by start time, then event ID. Result: events 103 and 101.

---

### Query 4: Ticket Sales and Revenue (WHERE, GROUP BY, HAVING, COUNT, SUM)
Requirement:
For events with more than two confirmed bookings, show confirmed bookings, tickets sold and revenue.

Explanation:
`WHERE` removes cancelled bookings before grouping, because `WHERE` filters rows.
`GROUP BY e.id, e.title` makes one group per event. Grouping by ID keeps two events with the same title (101 and 104) separate.
`HAVING COUNT(b.id) > 2` removes groups with two or fewer confirmed bookings, because `HAVING` filters groups after `COUNT` and `SUM` are calculated.
Revenue is summed from the stored `total_price`, so it uses the price at booking time.
The result is sorted by revenue (highest first), then event ID. Result: events 101, 107 and 104.

---

## Key Features
- Clean three-table design with proper keys and constraints
- Business rules enforced inside the database with triggers
- Price snapshot stored at booking time
- Use of INNER JOIN, NOT EXISTS, WHERE, GROUP BY, HAVING, COUNT and SUM
- All four queries tested in PostgreSQL against the assignment's sample dataset, and the output matches the expected results

---

## Viva Video
[Viva video link]()

---

## Conclusion
EventHive shows how an event booking platform can be modelled with three related tables, how business rules such as seat limits, cancellations and price snapshots can be enforced in PostgreSQL, and how joins, existence checks, filters and grouped reports answer an organizer's questions.